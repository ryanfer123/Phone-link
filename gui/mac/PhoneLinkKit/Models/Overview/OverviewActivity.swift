import Foundation
import PhoneLinkEngine

/// One row of Overview's recent activity: a conversation with unread messages, or a notification.
public struct OverviewActivityItem: Identifiable, Equatable, Sendable {
    public enum Source: Hashable, Sendable {
        case conversation(Int64)
        case notification(key: String, packageName: String)
    }

    public let source: Source
    public let title: String
    public let detail: String
    public let date: Date
    /// Unread messages of a conversation; 0 for a notification.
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
    /// The newest `limit` things waiting, newest first. `conversations` is `nil` while Messages shows
    /// none. As on the Dock badge, a message counts once: while Messages lists conversations, its
    /// notification is left out.
    public static func items(
        conversations: [Conversation]?,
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
        let posted = notifications.filter { conversations == nil || $0.openTarget != .messaging }.map { notification in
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
        return Array((unread + posted).sorted { $0.date > $1.date }.prefix(limit))
    }
}
