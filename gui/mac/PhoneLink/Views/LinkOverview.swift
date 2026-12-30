import SwiftUI
import PhoneLinkEngine
import PhoneLinkKit

struct LinkOverview: View {
    /// The entrance was played: the window keeps this, as the view goes with its section.
    @Binding var appeared: Bool
    @Environment(EngineController.self) private var controller
    @Environment(DeviceStatusModel.self) private var status
    @Environment(AppNavigator.self) private var navigator
    @Environment(FileTransferModel.self) private var files
    @Environment(\.openSettings) private var openSettings
    @Environment(HomeShare.self) private var share
    @Environment(MessagesModel.self) private var messages
    @Environment(NotificationsModel.self) private var notifications
    @Environment(CallsModel.self) private var calls
    @State private var choosing = false

    /// What waits on the phone; `nil` while there is no list to tell it from.
    private var activity: [OverviewActivityItem]? {
        let posted: [PhoneNotification]? = switch notifications.content {
        case .list: notifications.notifications
        case .empty: []
        default: nil
        }
        return OverviewActivity.shown(
            conversations: messages.showsConversations ? messages.conversations : nil,
            missedCalls: calls.showsHistory ? .init(unseen: calls.badgeCount, calls: calls.calls) : nil,
            notifications: posted
        )
    }

    private func open(_ source: OverviewActivityItem.Source) {
        switch source {
        case let .conversation(threadId): navigator.showConversation(threadId)
        case .missedCalls: navigator.show(.calls)
        case let .notification(key, _): navigator.showNotification(key)
        }
    }

    var body: some View {
        let connected = controller.connected && !controller.allFeaturesDisabled
        let live = connected && status.summary != nil
        ScrollView {
            OverviewPanel(
                name: controller.phone?.name ?? "Phone",
                model: controller.phone?.model,
                connected: connected, live: live,
                battery: live ? status.summary?.batteryPercent.map(Int.init) : nil,
                charging: status.lines.first(where: { $0.id == .battery })?.symbol.contains("bolt") == true,
                advice: controller.connectionAdvice, connectFailure: controller.connectFailure,
                reconnecting: controller.reconnecting,
                canSend: connected && files.canSend, isSending: files.isSending, share: share,
                activity: activity,
                emptiness: OverviewActivity.emptiness(
                    content: notifications.content,
                    notifications: notifications.notifications,
                    messagesShown: messages.showsConversations
                ),
                openActivity: open,
                reconnect: controller.refresh, send: { choosing = true },
                drive: files.usesGoogleDrive, folder: files.receivedFilesFolder?.lastPathComponent,
                openFolder: files.openReceivedFilesFolder, configure: {
                    UserDefaults.standard.set(SettingsPane.files.rawValue, forKey: PreferenceKeys.settingsPane)
                    openSettings()
                },
                appeared: $appeared
            )
            .padding(28)
            .frame(maxWidth: 850)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Overview")
        // The send window shows the progress and the outcome.
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            guard case let .success(urls) = result, !urls.isEmpty else { return }
            navigator.showSendFiles()
            files.sendFromWindow(urls)
        }
        .onDisappear { share.stop() }
        .onChange(of: live) { _, active in if !active { share.stop() } }
    }
}

/// Presentation-only inputs keep previews independent of cached phone content.
struct OverviewPanel: View {
    let name: String
    let model: String?
    let connected: Bool
    let live: Bool
    let battery: Int?
    let charging: Bool
    /// What to do about the connection, or what to update.
    let advice: String?
    let connectFailure: String?
    let reconnecting: Bool
    let canSend: Bool
    let isSending: Bool
    let share: HomeShare
    let activity: [OverviewActivityItem]?
    let emptiness: OverviewActivity.Emptiness
    let openActivity: (OverviewActivityItem.Source) -> Void
    let reconnect: () -> Void
    let send: () -> Void

    let drive: Bool
    let folder: String?
    let openFolder: () -> Void
    let configure: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Binding var appeared: Bool
    @State private var sendTargeted = false
    @State private var revealed = false
    @State private var confirm = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        Circle().fill(live ? Color.mint : Color.orange).frame(width: 8, height: 8)
                        Text(live ? "Live" : connected ? "Waiting for status" : "Offline")
                            .fontWeight(.semibold)
                        Text("·  Link to Windows").foregroundStyle(.secondary)
                    }
                    Text(name).font(.system(size: 28, weight: .bold, design: .rounded))
                        .lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                    if let model, model != name, !model.isEmpty {
                        Text(model).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                ViewThatFits(in: .horizontal) {
                    GalaxyArtwork(live: live, appeared: appeared)
                    Color.clear.frame(width: 0, height: 0)
                }
                ZStack {
                    Circle().stroke(.primary.opacity(0.08), lineWidth: 7)
                    if let battery {
                        Circle().trim(from: 0, to: appeared || reduceMotion ? CGFloat(min(max(battery, 0), 100)) / 100 : 0)
                            .stroke(AngularGradient(colors: [.blue, .teal, .mint, .blue], center: .center),
                                    style: StrokeStyle(lineWidth: 7, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: 2) {
                            Text("\(battery)%").font(.title2.bold()).monospacedDigit()
                                .contentTransition(.numericText())
                            Text(charging ? "Charging" : "Battery").font(.caption).foregroundStyle(.secondary)
                        }
                    } else {
                        Image(systemName: connected ? "iphone" : "iphone.slash").font(.largeTitle).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 90, height: 90)
                .animation(reduceMotion ? nil : .smooth(duration: 0.32), value: battery)
                .accessibilityElement(children: .combine)
            }
            .padding(24)
            .background(LinearGradient(colors: [.blue.opacity(0.14), .teal.opacity(0.09)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 20))
            .clipShape(RoundedRectangle(cornerRadius: 20))
            ContinuityStrip()
            if !live || advice != nil {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Connection").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                    // The steps matter only until every one is done; the header says Live from then on.
                    if !live {
                        HStack(spacing: 14) {
                            step("Phone selected", done: true)
                            step("Session connected", done: connected)
                            step("Live status", done: live)
                        }
                    }
                    HStack {
                        Text(advice ?? connectFailure ?? String(localized: "Waiting for a fresh update from your phone."))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        ReconnectButton(isReconnecting: reconnecting, showsProgressText: true, action: reconnect)
                    }
                }
            }
            if let activity {
                RecentActivity(items: activity, emptiness: emptiness, open: openActivity)
            }
            Divider()
            VStack(alignment: .leading, spacing: 16) {
                Text("Files").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                HStack(spacing: 14) {
                    icon("arrow.up.doc")
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Send to phone").font(.headline)
                        Text(canSend ? "Choose files to send with Link to Windows." : "File transfer is currently unavailable.")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Choose Files…", action: send).disabled(!canSend || isSending)
                }
                .contentShape(Rectangle())
                .background {
                    RoundedRectangle(cornerRadius: SidebarMetrics.moduleRadius, style: .continuous)
                        .strokeBorder(.tint, lineWidth: 2)
                        .opacity(sendTargeted ? 1 : 0)
                        .padding(-8)
                }
                .modifier(PhoneFileDrop(isEnabled: canSend, isTargeted: $sendTargeted))
                Divider().padding(.leading, 52)
                HStack(spacing: 14) {
                    icon(drive ? "externaldrive.fill" : "arrow.down.doc")
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Receive from phone").font(.headline)
                        if let folder {
                            HStack(spacing: 4) {
                                if drive { Text("Google Drive ›") }
                                Text(verbatim: folder).lineLimit(1).truncationMode(.middle)
                            }
                            .foregroundStyle(.secondary)
                        } else {
                            Text("Choose where to save new files from your phone.").foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if folder != nil { Button("Open Folder", action: openFolder) }
                    Button(action: configure) { Image(systemName: "slider.horizontal.3") }
                        .help("File Settings").accessibilityLabel("File Settings")
                }
                Divider().padding(.leading, 52)
                HStack(alignment: .center, spacing: 14) {
                    icon("folder.badge.person.crop")
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Browse this Mac").font(.headline)
                        Text("Home folder · Read-only · 15 minutes").foregroundStyle(.secondary)
                    }
                    Spacer()
                    if share.running {
                        Button("Stop Sharing", role: .destructive) { share.stop() }
                    } else {
                        Button("Start Sharing…") { confirm = true }.buttonStyle(.borderedProminent).disabled(!live)
                    }
                }
                if let details = share.details {
                    session(details)
                } else if share.running {
                    ProgressView().controlSize(.small)
                } else if share.failed {
                    Text("Couldn’t start sharing. Check your local Wi-Fi connection and try again.").foregroundStyle(.orange)
                } else {
                    Text(live ? "Use Samsung My Files to download files over SFTP. Sharing is off." :
                            "Sharing is off. A live phone connection is required.")
                        .foregroundStyle(.secondary).font(.callout)
                }
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: appeared)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: live)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: share.running)
        .onAppear { appeared = true }
        .onChange(of: share.running) { _, _ in revealed = false }
        .alert("Share your entire home folder?", isPresented: $confirm) {
            Button("Cancel", role: .cancel) {}
            Button("Start Sharing") { if live { share.start() } }
        } message: {
            Text("The first local device using the temporary password can read and download your files, including hidden and private files. Use trusted Wi-Fi and keep the password private. Sharing stops when you leave Overview, lock this Mac, disconnect or reach 15 minutes.")
        }
    }

    private func step(_ title: LocalizedStringKey, done: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(done ? Color.teal : .secondary)
                .accessibilityLabel(done ? "Complete" : "Pending")
            Text(title).font(.callout.weight(.medium))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 18, weight: .medium))
            .foregroundStyle(Color.accentColor).frame(width: 38, height: 38)
            .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            .accessibilityHidden(true)
    }

    private func session(_ details: HomeShare.Details) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Sharing · Read-only", systemImage: "lock.fill").font(.headline)
                Spacer()
                Text(share.expiry, style: .timer).monospacedDigit().fixedSize()
            }
            Text("On your Galaxy, open My Files → Network storage → Add → SFTP. Compare the server fingerprint if prompted. Keep Overview open.")
                .fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 7) {
                GridRow { Text("Server"); Text(verbatim: details.address).monospaced() }
                GridRow { Text("Port"); Text(verbatim: String(details.port)).monospaced() }
                GridRow { Text("Username"); Text(verbatim: "galaxy").monospaced() }
                GridRow {
                    Text("Password")
                    HStack {
                        Text(verbatim: revealed ? details.password : "••••••••••••••••").monospaced().privacySensitive()
                        Button(revealed ? "Hide" : "Reveal") { revealed.toggle() }
                    }
                }
                GridRow { Text("Fingerprint"); Text(verbatim: details.fingerprint).font(.caption.monospaced()) }
            }
        }
        .padding(16)
        .background(Color.teal.opacity(scheme == .dark ? 0.14 : 0.08), in: RoundedRectangle(cornerRadius: 13))
    }
}
