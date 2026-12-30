import Foundation
import PhoneLinkEngine

/// One row of Overview's recent activity: a conversation with unread messages, the missed calls, or a
/// notification.
public struct OverviewActivityItem: Identifiable, Equatable, Sendable {
    public enum Source: Hashable, Sendable {
        case conversation(Int64)
        case missedCalls
        case notification(key: String, packageName: String)
    }

    public let source: Source
    public let title: String
    public let detail: String
    public let date: Date
    /// Unread messages of a conversation; 0 for the other rows.
    public let unread: Int

    public var id: Source { source }

    public init(source: Source, title: String, detail: String, date: Date, unread: Int) {
        self.source = source
        self.title = title
        self.detail = detail
        self.date = date
        self.unread = unread
    }
}

public enum OverviewActivity {
    /// The missed calls not yet seen, as one row.
    public struct MissedCalls: Equatable, Sendable {
        let count: Int
        let latest: CallHistoryItem

        /// `nil` when none is unseen, or the history does not hold the call.
        public init?(unseen: Int, calls: [CallHistoryItem]) {
            guard unseen > 0, let latest = calls.filter({ $0.kind == .missed }).max(by: { $0.startMs < $1.startMs }) else { return nil }
            count = unseen
            self.latest = latest
        }
    }

    /// What Overview says when nothing is listed.
    public enum Emptiness: Equatable, Sendable {
        /// Nothing waits in any list.
        case caughtUp
        /// No message waits; of the notifications nothing is known (not allowed, not loaded), or some
        /// are there that tell of messages already read.
        case noUnreadMessages
        /// No notification waits; Messages shows no conversations.
        case noNotifications
    }

    /// The empty list's text. `messagesShown` is false while Messages shows no conversations.
    public static func emptiness(content: NotificationsContent, notifications: [PhoneNotification], messagesShown: Bool) -> Emptiness {
        guard content == .empty || (content == .list && notifications.isEmpty) else { return .noUnreadMessages }
        return messagesShown ? .caughtUp : .noNotifications
    }

    /// The apps with notifications waiting in Notifications, the newest one's first. Messages' and
    /// calls' are counted in their own sections.
    public static func waitingApps(in notifications: [PhoneNotification], limit: Int = 4) -> [String] {
        var names: [String] = []
        for notification in notifications.sorted(by: { $0.timeMs > $1.timeMs })
            where notification.openTarget == .notifications && !names.contains(notification.packageName) {
            names.append(notification.packageName)
            if names.count == limit { break }
        }
        return names
    }

    /// The rows Overview shows: `nil` when it has nothing to say, because Messages shows no
    /// conversations and Notifications no list (each `nil` then), and no call was missed.
    public static func shown(
        conversations: [Conversation]?,
        missedCalls: MissedCalls?,
        notifications: [PhoneNotification]?
    ) -> [OverviewActivityItem]? {
        guard conversations != nil || missedCalls != nil || notifications != nil else { return nil }
        return items(conversations: conversations, missedCalls: missedCalls, notifications: notifications ?? [])
    }

    /// The newest `limit` things waiting, newest first. The missed calls and the newest unread
    /// conversation are always among them: a busy hour of notifications must not hide them. `conversations` is `nil` while Messages shows
    /// none. As on the Dock badge, a message counts once: while Messages lists conversations, its
    /// notification is left out. So is a call's while the missed calls have their row.
    public static func items(
        conversations: [Conversation]?,
        missedCalls: MissedCalls? = nil,
        notifications: [PhoneNotification],
        limit: Int = 5
    ) -> [OverviewActivityItem] {
        let unread = (conversations ?? []).filter { !$0.hidden && $0.unread > 0 }.map { conversation in
            OverviewActivityItem(
                source: .conversation(conversation.threadId),
                title: MessagesFormat.title(conversation),
                detail: MessagesFormat.preview(conversation),
                date: NotificationTimeText.date(ofUnixMs: conversation.latestMs),
                unread: Int(conversation.unread)
            )
        }
        let missed = missedCalls.map { missed in
            let name = CallsFormat.name(missed.latest)
            return OverviewActivityItem(
                source: .missedCalls,
                title: String(localized: "\(missed.count) missed calls"),
                detail: missed.count == 1 ? name : String(localized: "Latest from \(name)"),
                date: CallsFormat.date(ms: missed.latest.startMs),
                unread: 0
            )
        }
        let listed = notifications.filter { notification in
            switch notification.openTarget {
            case .notifications: true
            case .messaging: conversations == nil
            case .calls: missedCalls == nil
            }
        }
        let posted = listed.map { notification in
            let app = NotificationsModel.appName(of: notification)
            let title = notification.title ?? ""
            return OverviewActivityItem(
                source: .notification(key: notification.key, packageName: notification.packageName),
                title: title.isEmpty ? app : title,
                detail: NotificationsModel.preview(of: notification),
                date: NotificationTimeText.date(ofUnixMs: notification.timeMs),
                unread: 0
            )
        }
        let newestFirst = { (a: OverviewActivityItem, b: OverviewActivityItem) in a.date > b.date }
        let messages = unread.sorted(by: newestFirst)
        let kept = Array(([missed].compactMap(\.self) + messages.prefix(1)).prefix(limit))
        let others = (messages.dropFirst() + posted).sorted(by: newestFirst)
        return (kept + others.prefix(limit - kept.count)).sorted(by: newestFirst)
    }
}
