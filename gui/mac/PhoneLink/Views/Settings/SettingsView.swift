import AppKit
import PhoneLinkKit
import SwiftUI

/// The Settings window: a sidebar of panes like the main window's, with the phone and the account on
/// top, and the chosen pane beside it. It reopens on the pane shown last.
struct SettingsView: View {
    @Environment(SettingsModel.self) private var model
    @AppStorage(PreferenceKeys.settingsPane) private var pane = SettingsPane.general

    var body: some View {
        // The sidebar is the only way between the panes, so it stays.
        NavigationSplitView(columnVisibility: .constant(.all)) {
            SettingsSidebar(selection: $pane)
                .toolbar(removing: .sidebarToggle)
                .navigationSplitViewColumnWidth(min: 220, ideal: 220, max: 260)
        } detail: {
            detail
                .navigationTitle(pane.title)
        }
        .frame(width: 780, height: 600)
        // Without a window open the app has no Dock icon and is not active: the window would open
        // behind the active app's.
        .onAppear { NSApp.activate() }
        .alert(model.failure?.title ?? "", isPresented: failurePresented, presenting: model.failure) { _ in
        } message: { failure in
            Text(failure.message)
        }
    }

    @ViewBuilder private var detail: some View {
        switch pane {
        case .general: SettingsGeneralPane()
        case .notifications: SettingsNotificationsPane()
        case .messages: SettingsMessagesPane()
        case .calls: SettingsCallsPane()
        case .photos: SettingsPhotosPane()
        case .files: SettingsFilesPane()
        case .camera: SettingsCameraPane()
        case .mirroring: SettingsMirroringPane()
        case .account: SettingsAccountPane()
        case .advanced: SettingsAdvancedPane()
        }
    }

    private var failurePresented: Binding<Bool> {
        Binding(get: { model.failure != nil }, set: { if !$0 { model.failure = nil } })
    }
}

/// The panes: the phone and its account, the app itself, what the phone brings to this Mac, and what
/// is seldom needed.
private struct SettingsSidebar: View {
    @Binding var selection: SettingsPane
    @FocusState private var focused: Bool

    private static let groups: [[SettingsPane]] = [
        [.general, .notifications],
        [.messages, .calls, .photos, .files, .mirroring, .camera],
        [.advanced],
    ]

    var body: some View {
        List(selection: Binding<SettingsPane?>(get: { selection }, set: { if let pane = $0 { selection = pane } })) {
            Section {
                AccountRow()
                    .tag(SettingsPane.account)
            }
            ForEach(Self.groups, id: \.self) { panes in
                Section {
                    ForEach(panes, id: \.self) { pane in
                        HStack(spacing: 10) {
                            SymbolTile(symbol: pane.symbol, color: pane.color)
                            Text(pane.title).lineLimit(1)
                        }
                        .padding(.vertical, 2)
                        .accessibilityElement(children: .combine)
                        .tag(pane)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        // The arrow keys move between the panes from the start, not through the first pane's switches.
        .focused($focused)
        .onAppear { focused = true }
    }
}

/// The phone with its wallpaper, over the pane it opens: the account and its phones.
private struct AccountRow: View {
    @Environment(EngineController.self) private var controller
    @Environment(WallpaperModel.self) private var wallpaper

    var body: some View {
        HStack(spacing: 10) {
            PhoneWallpaperThumbnail(image: wallpaper.image)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(controller.phone?.name ?? String(localized: "Phone"))
                    .font(.headline)
                    .lineLimit(1)
                Text("Account and phones")
                    .font(.callout)
                    // Not secondary, which the sidebar's material fades until it is hard to read.
                    .foregroundStyle(.primary.opacity(0.7))
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

private extension SettingsPane {
    var title: String {
        switch self {
        case .general: String(localized: "General")
        case .notifications: String(localized: "Notifications")
        case .messages: String(localized: "Messages")
        case .calls: String(localized: "Calls")
        case .photos: String(localized: "Photos")
        case .files: String(localized: "Files")
        case .camera: String(localized: "Camera")
        case .mirroring: String(localized: "Phone Screen")
        case .account: String(localized: "Account")
        case .advanced: String(localized: "Advanced")
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .notifications: "bell.fill"
        case .messages: "message.fill"
        case .calls: "phone.fill"
        case .photos: "photo.stack.fill"
        case .files: "folder.fill"
        case .camera: "camera.fill"
        case .mirroring: "iphone"
        case .account: "person.fill"
        case .advanced: "wrench.and.screwdriver.fill"
        }
    }

    /// A section's pane has the section's color.
    var color: Color {
        switch self {
        case .general, .advanced, .account: .gray
        case .notifications: .orange
        case .messages: .green
        case .calls: .mint
        case .photos: .indigo
        case .files: .blue
        case .camera: .teal
        case .mirroring: .purple
        }
    }
}

extension View {
    /// A pane's form, which scrolls when it is taller than the window.
    func settingsPaneForm() -> some View {
        formStyle(.grouped)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Rows that are seldom needed, folded under one that opens them. The whole row does, unlike a
/// `DisclosureGroup`, where only its small triangle takes the click.
struct SettingsDisclosure<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content
    @State private var isExpanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { isExpanded.toggle() }
        } label: {
            HStack {
                Text(title)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isExpanded ? Text("Expanded") : Text("Collapsed"))
        if isExpanded {
            content
        }
    }
}

/// The line a pane shows until the engine runs; its controls are disabled meanwhile.
struct SettingsUnavailableNote: View {
    var body: some View {
        Section {
            Text("Settings are available once Phone Link is connected.")
                .foregroundStyle(.secondary)
        }
    }
}

/// Access the phone has not given this Mac yet, with a button that asks for it on the phone. Once the
/// phone allows it there is nothing left to do, and the row is gone.
struct SettingsAccessRow: View {
    let title: LocalizedStringKey
    let allowed: Bool
    let pending: Bool
    /// Alerts and the rest work without it.
    var isOptional = false
    let request: () -> Void

    var body: some View {
        if !allowed {
            LabeledContent {
                if pending {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                            .accessibilityHidden(true)
                        Text("Waiting for your phone…")
                    }
                } else {
                    Button("Send Request to Phone", action: request)
                }
            } label: {
                if isOptional {
                    Text(title)
                } else {
                    Label {
                        Text(title)
                    } icon: {
                        Image(systemName: "exclamationmark.circle.fill")
                            .foregroundStyle(.orange)
                            .accessibilityHidden(true)
                    }
                }
                // The phone shows the request only once it is unlocked.
                if pending {
                    Text("Unlock your phone to continue.")
                } else {
                    Text("Your phone needs to allow this.")
                }
            }
        }
    }
}
