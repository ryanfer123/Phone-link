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
    @Environment(LiveModel.self) private var liveModel
    @State private var choosing = false

    /// What waits on the phone besides `live`; `nil` while there is no list to tell it from.
    private func activity(besides live: [LiveItem]) -> [OverviewActivityItem]? {
        let posted: [PhoneNotification]? = switch notifications.content {
        // What is live has its own card.
        case .list: notifications.notifications.filter { notification in !live.contains { $0.notificationKey == notification.key } }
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
        let underWay = liveModel.posted
        ScrollView {
            OverviewPanel(
                name: controller.phone?.name ?? "Phone",
                model: controller.phone?.model,
                connected: connected, live: live,
                summary: status.summary,
                charging: status.lines.first(where: { $0.id == .battery })?.symbol.contains("bolt") == true,
                advice: controller.connectionAdvice, connectFailure: controller.connectFailure,
                reconnecting: controller.reconnecting,
                canSend: connected && files.canSend, isSending: files.isSending, share: share,
                underWay: underWay,
                openNotification: navigator.showNotification,
                activity: activity(besides: underWay),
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
    let summary: PhoneStatusSummary?
    let charging: Bool
    /// What to do about the connection, or what to update.
    let advice: String?
    let connectFailure: String?
    let reconnecting: Bool
    let canSend: Bool
    let isSending: Bool
    let share: HomeShare
    /// The phone's live notifications.
    let underWay: [LiveItem]
    let openNotification: (String) -> Void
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

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            PhoneHero(name: name, model: model, connected: connected, summary: live ? summary : nil,
                      charging: charging, appeared: appeared)
            if !underWay.isEmpty {
                LiveNow(items: underWay, open: openNotification)
                    .transition(.opacity)
            }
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
            OverviewFiles(live: live, canSend: canSend, isSending: isSending, drive: drive, folder: folder,
                          share: share, send: send, openFolder: openFolder, configure: configure)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: appeared)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: live)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: share.running)
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: underWay.map(\.id))
        .onAppear { appeared = true }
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
}
