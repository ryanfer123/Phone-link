import PhoneLinkEngine

/// What waits in the sidebar's sections, each thing counted once: the number on the app's Dock icon,
/// and each section's own in the sidebar and the menu bar extra.
///
/// A notification that tells of a message or of a call is left out while Messages or Calls counts
/// that message or call itself, as Phone Link on Windows leaves it out of its taskbar number.
public enum DockBadge {
    /// What the sections hold.
    public struct Sections: Equatable, Sendable {
        /// Unread messages; `nil` while Messages shows no conversations.
        public var messages: Int?
        /// Missed calls not yet seen; `nil` while Calls shows no history.
        public var calls: Int?
        /// Where each notification of the list opens.
        public var notifications: [NotificationOpenTarget]

        public init(messages: Int?, calls: Int?, notifications: [NotificationOpenTarget]) {
            self.messages = messages
            self.calls = calls
            self.notifications = notifications
        }

        /// What the models show now.
        @MainActor
        public init(messages: MessagesModel, calls: CallsModel, notifications: NotificationsModel) {
            self.init(
                messages: messages.showsConversations ? messages.unreadCount : nil,
                calls: calls.showsHistory ? calls.badgeCount : nil,
                notifications: notifications.content == .list ? notifications.notifications.map(\.openTarget) : []
            )
        }
    }

    public static func count(_ sections: Sections) -> Int {
        AppSection.allCases.reduce(0) { $0 + count(of: $1, in: sections) }
    }

    /// What waits in one section: 0 for a section that is switched off or counts nothing.
    public static func count(of section: AppSection, in sections: Sections) -> Int {
        switch section {
        case .messages: sections.messages ?? 0
        case .calls: sections.calls ?? 0
        case .notifications:
            sections.notifications.count { target in
                switch target {
                case .notifications: true
                case .messaging: sections.messages == nil
                case .calls: sections.calls == nil
                }
            }
        case .overview, .contacts, .photos, .apps: 0
        }
    }

    /// The Dock tile's label: the count, or none when nothing waits.
    public static func label(_ sections: Sections) -> String? {
        let count = count(sections)
        return count > 0 ? String(count) : nil
    }
}
