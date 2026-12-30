import AppKit
import PhoneLinkKit
import SwiftUI
import UniformTypeIdentifiers

/// The sidebar's grid: containers sit on the selection highlight's edges (10 pt in from the sidebar),
/// content on the row icons' column (19 pt in), so the phone area lines up with the section list.
enum SidebarMetrics {
    static let edge: CGFloat = 10
    static let content: CGFloat = 19
    /// The leading picture of a row (the phone, album art), so the text after it starts on one line.
    static let leadingColumn: CGFloat = 28
    static let moduleRadius: CGFloat = 12
}

/// The top of the sidebar, shown whatever section is selected: the phone and its status, and why it
/// is not connected (and Reconnect). Files dropped on it are sent to the phone.
struct PhoneArea: View {
    @Environment(EngineController.self) private var controller

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PhoneHeader()
                .padding(.horizontal, SidebarMetrics.content - SidebarMetrics.edge)
            if controller.phone != nil, let advice = controller.connectionAdvice {
                ConnectionNotice(advice: advice)
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 12)
        .modifier(SidebarFileDrop())
    }
}

/// The bottom of the sidebar, shown whatever section is selected: the phone's controls. Files dropped
/// on them are sent to the phone.
struct PhoneControls: View {
    var body: some View {
        PhoneControlTiles()
            .padding(.bottom, SidebarMetrics.edge)
            .modifier(SidebarFileDrop())
    }
}

/// Insets a part of the sidebar and lets it take files for the phone, with a ring while they are over it.
private struct SidebarFileDrop: ViewModifier {
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, SidebarMetrics.edge)
            .background {
                RoundedRectangle(cornerRadius: SidebarMetrics.moduleRadius, style: .continuous)
                    .strokeBorder(.tint, lineWidth: 2)
                    .opacity(isTargeted ? 1 : 0)
                    .padding(.horizontal, SidebarMetrics.edge / 2)
            }
            .modifier(PhoneFileDrop(isTargeted: $isTargeted))
    }
}

/// Sends files dropped on the view to the phone. While they cannot be sent now, because sending is not
/// offered or another send runs, the view takes no files and is not targeted.
struct PhoneFileDrop: ViewModifier {
    /// The view can take files as far as it knows.
    var isEnabled = true
    @Binding var isTargeted: Bool
    @Environment(FileTransferModel.self) private var files
    @Environment(AppNavigator.self) private var navigator

    private var takesFiles: Bool { isEnabled && files.canSend && !files.isSending }

    func body(content: Content) -> some View {
        content
            .onDrop(of: takesFiles ? [.fileURL] : [], isTargeted: $isTargeted) { providers in
                guard takesFiles else { return false }
                Task { await send(providers) }
                return true
            }
            .onChange(of: takesFiles) { _, takes in
                if !takes { isTargeted = false }
            }
    }

    /// Sends the dropped files from the send window, which shows the progress and the outcome.
    private func send(_ providers: [NSItemProvider]) async {
        var urls: [URL] = []
        for provider in providers {
            if let url = try? await provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier) as? URL {
                urls.append(url)
            } else if let data = try? await provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier) as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil) {
                urls.append(url)
            }
        }

        guard !urls.isEmpty else { return }
        navigator.showSendFiles()
        files.sendFromWindow(urls)
    }
}

/// The phone's picture and name, and under the name its status bar — or, while it is not connected,
/// what is happening instead. The name opens a menu: the account's other phones, pairing one, and
/// the phone's storage in the Finder. The picture opens the phone's screen.
private struct PhoneHeader: View {
    @Environment(EngineController.self) private var controller
    @Environment(WallpaperModel.self) private var wallpaper
    @Environment(ScreenMirroringModel.self) private var mirroring
    @Environment(DeviceStatusModel.self) private var deviceStatus

    var body: some View {
        HStack(spacing: 10) {
            Button {
                NSApp.activate()
                mirroring.openPhoneScreen()
            } label: {
                PhoneWallpaperThumbnail(image: wallpaper.image)
            }
            .buttonStyle(.plain)
            .disabled(!mirroring.isOffered)
            .help(mirroring.isOffered ? Text("Open Phone Screen") : Text(verbatim: ""))
            .accessibilityLabel("Open Phone Screen")
            VStack(alignment: .leading, spacing: 4) {
                PhoneNameMenu()
                if controller.connected, let summary = deviceStatus.summary {
                    HStack(spacing: 7) {
                        Circle().fill(.green).frame(width: 7, height: 7).accessibilityLabel("Connected")
                        StatusLine(summary: summary)
                    }
                } else {
                    ConnectionLine()
                }
            }
            Spacer(minLength: 0)
        }
    }
}

/// The phone's name as a menu.
private struct PhoneNameMenu: View {
    @Environment(EngineController.self) private var controller
    @Environment(AppNavigator.self) private var navigator
    @Environment(PhoneFilesModel.self) private var phoneFiles

    var body: some View {
        Menu {
            if phoneFiles.enabled {
                Button("Show in Finder") { Task { await phoneFiles.showInFinder() } }
                if let storage = phoneFiles.storageStatus {
                    Text(storage)
                }
                Divider()
            }
            if controller.phones.count > 1 {
                Picker("Phone", selection: Binding(
                    get: { controller.phone?.id ?? "" },
                    set: { controller.selectPhone($0) }
                )) {
                    ForEach(controller.phones, id: \.id) { phone in
                        Text(phone.name).tag(phone.id)
                    }
                }
                .pickerStyle(.inline)
                Divider()
            }
            Button("Pair a New Phone…") { navigator.showPairing() }
        } label: {
            HStack(spacing: 4) {
                Text(controller.phone?.name ?? String(localized: "Phone"))
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The phone's status bar, in its own order: Wi-Fi, cellular, then the battery's percentage and
/// glyph. The gaps are set per glyph, because SF Symbols carry uneven side bearings: a uniform
/// spacing shows uneven gaps. Seen: 8 pt between items, 3 pt between the percentage and its glyph;
/// the glyphs sit on the percentage's baseline.
private struct StatusLine: View {
    let summary: PhoneStatusSummary

    var body: some View {
        HStack(spacing: 0) {
            if let wifi = summary.wifi {
                glyph(wifi)
                    .offset(y: -0.5)
                    .padding(.trailing, 4.5)
            }
            if let cellular = summary.cellular {
                glyph(cellular)
                    .offset(y: -1)
                    .padding(.trailing, 5)
            }
            if let percent = summary.batteryPercent {
                Text("\(percent)%")
                    .monospacedDigit()
                    .accessibilityHidden(true)
            }
            if let battery = summary.battery {
                glyph(battery)
            }
        }
        .font(.subheadline)
        .imageScale(.medium)
        .foregroundStyle(.secondary)
    }

    private func glyph(_ glyph: PhoneStatusSummary.Glyph) -> some View {
        Group {
            if let value = glyph.variableValue {
                Image(systemName: glyph.symbol, variableValue: value)
            } else {
                Image(systemName: glyph.symbol)
            }
        }
        .accessibilityLabel(glyph.label)
    }
}

/// What the status line says while the phone is not connected.
private struct ConnectionLine: View {
    @Environment(EngineController.self) private var controller

    var body: some View {
        HStack(spacing: 5) {
            if controller.allFeaturesDisabled {
                Text("Link to Windows is turned off")
            } else if controller.connected {
                Circle().fill(.green).frame(width: 7, height: 7)
                Text("Connected")
            } else if controller.phone == nil || controller.reconnecting {
                ProgressView().controlSize(.mini)
                Text("Connecting…")
            } else {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text("Not connected")
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }
}

/// While the phone cannot be reached, Link to Windows is turned off on it, or this app or Link to
/// Windows is too old for the other: the reason or what to do, and Reconnect. The header already names
/// the connection state, so this row gives only that. The turned-off state ends only with the phone's reply to a request this Mac
/// sends, and an updated Link to Windows reports its version in that reply, which Reconnect sends at
/// once.
private struct ConnectionNotice: View {
    let advice: String
    @Environment(EngineController.self) private var controller

    var body: some View {
        HStack(spacing: 8) {
            Text(advice)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            ReconnectButton(isReconnecting: controller.reconnecting, action: controller.refresh)
                .controlSize(.small)
        }
        .padding(.horizontal, SidebarMetrics.content - SidebarMetrics.edge)
        .padding(.vertical, 8)
        .background(SidebarModuleFill(), in: RoundedRectangle(cornerRadius: SidebarMetrics.moduleRadius, style: .continuous))
    }
}

/// Reconnect; while that runs, a spinner in the button's place and as wide, so the advice beside it stays
/// where it is: it says what to do on the phone, which the reconnect may be waiting for.
struct ReconnectButton: View {
    let isReconnecting: Bool
    /// The spinner says what it is for; not in the sidebar, whose header does, and which has no room.
    var showsProgressText = false
    let action: () -> Void

    var body: some View {
        ZStack(alignment: showsProgressText ? .trailing : .center) {
            Button("Reconnect", action: action)
                .disabled(isReconnecting)
                .opacity(isReconnecting ? 0 : 1)
                .accessibilityHidden(isReconnecting)
            // Always laid out, so nothing moves when it shows.
            HStack(spacing: 6) {
                if isReconnecting {
                    ProgressView().controlSize(.small)
                }
                if showsProgressText {
                    Text("Connecting…").foregroundStyle(.secondary)
                }
            }
            .fixedSize()
            .opacity(isReconnecting ? 1 : 0)
            .help("Connecting…")
            .allowsHitTesting(isReconnecting)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Connecting…")
            .accessibilityHidden(!isReconnecting)
        }
    }
}

/// The phone's controls, each only while the phone offers it: what can be done with the phone (Find
/// Phone, Send Files, Phone Screen) in one row, then its modes (Do Not Disturb, Ringer, Hotspot,
/// Clipboard) two per row, the last of an odd number as wide as both. While the phone is not connected
/// its modes are unknown, so the tiles show names only and cannot be clicked — except
/// Clipboard, a setting this Mac keeps, which works then as it does in Settings.
private struct PhoneControlTiles: View {
    @Environment(EngineController.self) private var controller
    @Environment(DeviceStatusModel.self) private var deviceStatus
    @Environment(HotspotModel.self) private var hotspot
    @Environment(ScreenMirroringModel.self) private var mirroring
    @Environment(FileTransferModel.self) private var files
    @Environment(SettingsModel.self) private var settings
    @Environment(AppNavigator.self) private var navigator

    var body: some View {
        let tiles = self.tiles
        let actions = tiles.filter { Self.isAction($0.id) }
        let modes = tiles.filter { !Self.isAction($0.id) }
        VStack(spacing: 6) {
            if !actions.isEmpty {
                HStack(spacing: 6) {
                    ForEach(actions) { tile in
                        PhoneActionButton(tile: tile) { perform(tile.id) }
                    }
                }
            }
            ForEach(Array(stride(from: 0, to: modes.count, by: 2)), id: \.self) { first in
                HStack(spacing: 6) {
                    ForEach(modes[first..<min(first + 2, modes.count)]) { tile in
                        PhoneControlTileView(tile: tile) { perform(tile.id) }
                    }
                }
            }
        }
    }

    private static func isAction(_ kind: PhoneControlTile.Kind) -> Bool {
        switch kind {
        case .findPhone, .sendFiles, .phoneScreen: true
        case .doNotDisturb, .ringer, .hotspot, .clipboard: false
        }
    }

    private var tiles: [PhoneControlTile] {
        let all: [PhoneControlTile?] = [
            deviceStatus.doNotDisturbTile,
            deviceStatus.ringerTile,
            hotspot.tile,
            deviceStatus.findPhoneTile,
            files.canSend ? PhoneControlTile(.sendFiles, String(localized: "Send Files"), symbol: "arrow.up.doc") : nil,
            mirroring.isOffered ? PhoneControlTile(.phoneScreen, String(localized: "Phone Screen"), symbol: "apps.iphone") : nil,
            settings.clipboardTile,
        ]

        return all.compactMap { tile in
            guard let tile else { return nil }
            if tile.id == .clipboard { return tile }
            if !controller.connected { return tile.unavailable(because: controller.connectionAdvice) }
            // Connected, but the phone has not told its modes yet.
            if !tile.isEnabled, !tile.isBusy, !tile.isOn, deviceStatus.summary == nil {
                return tile.unavailable(because: controller.connectionAdvice ?? String(localized: "Waiting for a fresh update from your phone."))
            }
            return tile
        }
    }

    private func perform(_ kind: PhoneControlTile.Kind) {
        switch kind {
        case .doNotDisturb: deviceStatus.toggleDoNotDisturb()
        case .ringer: deviceStatus.cycleRingerMode()
        case .findPhone: deviceStatus.findPhone()
        case .hotspot: hotspot.toggle()
        case .sendFiles: navigator.showSendFiles()
        case .phoneScreen:
            NSApp.activate()
            mirroring.openPhoneScreen()
        case .clipboard: settings.toggleClipboardSharing()
        }
    }
}

/// Something to do with the phone: its symbol over its name.
private struct PhoneActionButton: View {
    let tile: PhoneControlTile
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SidebarMetrics.moduleRadius, style: .continuous)
        Button(action: action) {
            VStack(spacing: 4) {
                Group {
                    if tile.isBusy {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: tile.symbol)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(tile.isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                    }
                }
                .frame(height: 20)
                Text(tile.state ?? tile.title)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(.primary.opacity(hover && tile.isEnabled ? 0.06 : 0), in: shape)
            .background(SidebarModuleFill(), in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .disabled(!tile.isEnabled)
        .opacity(tile.isEnabled || tile.isBusy || tile.isOn ? 1 : 0.5)
        .help(tile.help ?? "")
        .accessibilityLabel(tile.fullTitle)
        .accessibilityValue(tile.state ?? "")
    }
}

/// One tile: a 26 pt circle with the symbol (filled with the accent color while on), the control's
/// name and its state. Every symbol is drawn at one point size, as SF Symbols are optically matched
/// at a size; 11 pt leaves Ringer a margin inside the circle.
private struct PhoneControlTileView: View {
    let tile: PhoneControlTile
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hover = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SidebarMetrics.moduleRadius, style: .continuous)
        Button(action: action) {
            HStack(spacing: 6) {
                Group {
                    if tile.isBusy {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: tile.symbol)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(tile.isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                    }
                }
                .frame(width: 26, height: 26)
                .background(tile.isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.08)), in: Circle())
                VStack(alignment: .leading, spacing: 0) {
                    Text(tile.title)
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.9)
                    if let state = tile.state {
                        Text(state)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, SidebarMetrics.content - SidebarMetrics.edge)
            .frame(minHeight: 44)
            .background(.primary.opacity(hover && tile.isEnabled ? 0.06 : 0), in: shape)
            .background(SidebarModuleFill(), in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(reduced ? nil : .snappy(duration: 0.24), value: tile.isOn)
        .disabled(!tile.isEnabled)
        .opacity(tile.isEnabled || tile.isBusy || tile.isOn ? 1 : 0.5)
        .help(tile.help ?? "")
        .accessibilityLabel(tile.fullTitle)
        .accessibilityValue(tile.state ?? "")
    }
}

/// The fill of the sidebar's modules: raised above the sidebar in both appearances — translucent
/// white in light mode, a faint white in dark mode (dark surfaces rise by getting lighter).
struct SidebarModuleFill: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        environment.colorScheme == .dark ? Color.white.opacity(0.09) : Color.white.opacity(0.55)
    }
}
