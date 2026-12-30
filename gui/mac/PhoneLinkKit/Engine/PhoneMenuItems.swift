/// What the menu bar extra's menu shows of the connection and of what waits.
public struct PhoneMenuItems: Equatable, Sendable {
    public enum Connection: Equatable, Sendable {
        case reconnect
        /// A reconnect is under way.
        case connecting
    }

    /// A section with something in it to look at.
    public struct Waiting: Equatable, Identifiable, Sendable {
        public let section: AppSection
        public let count: Int

        public var id: AppSection { section }

        public var title: String {
            switch section {
            case .messages: String(localized: "\(count) Unread Messages")
            case .calls: String(localized: "\(count) Missed Calls")
            case .overview, .notifications, .contacts, .photos, .apps: String(localized: "\(count) Notifications")
            }
        }
    }

    /// `nil` while the phone is live.
    public let connection: Connection?
    /// The sections with something waiting, in the sidebar's order.
    public let waiting: [Waiting]

    public init(sections: DockBadge.Sections, live: Bool, reconnecting: Bool) {
        connection = live ? nil : reconnecting ? .connecting : .reconnect
        waiting = AppSection.allCases.compactMap { section in
            let count = DockBadge.count(of: section, in: sections)
            return count > 0 ? Waiting(section: section, count: count) : nil
        }
    }
}
