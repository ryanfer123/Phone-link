import Foundation
import PhoneLinkEngine

/// A command Quick Find offers beside what it finds.
public enum QuickFindAction: Hashable, Sendable {
    case section(AppSection)
    case newMessage
    case sendFiles
    case phoneScreen
    case findPhone
    case doNotDisturb
    case hotspot
    case reconnect
    case settings
}

/// One row of Quick Find: a command, or something of the phone's to open.
public struct QuickFindItem: Identifiable, Equatable, Sendable {
    public enum Target: Hashable, Sendable {
        case action(QuickFindAction)
        case conversation(Int64)
        case contact(id: Int64, hasPhoto: Bool)
        case app(packageName: String)
        case notification(key: String, packageName: String)
    }

    public let target: Target
    public let title: String
    public let subtitle: String
    /// SF Symbol of a command's row; the other rows show a picture of what they open.
    public let symbol: String?
    /// Text that finds the row without showing on it: numbers, other names, a longer body.
    let keywords: [String]

    public var id: Target { target }

    public init(_ target: Target, title: String, subtitle: String = "", symbol: String? = nil, keywords: [String] = []) {
        self.target = target
        self.title = title
        self.subtitle = subtitle
        self.symbol = symbol
        self.keywords = keywords
    }
}

/// The kinds of rows, in the order they show when they match equally well.
public enum QuickFindGroup: CaseIterable, Sendable {
    case actions, messages, contacts, apps, notifications

    public var title: String {
        switch self {
        case .actions: String(localized: "Actions")
        case .messages: String(localized: "Messages")
        case .contacts: String(localized: "Contacts")
        case .apps: String(localized: "Apps")
        case .notifications: String(localized: "Notifications")
        }
    }
}

public struct QuickFindSection: Identifiable, Equatable, Sendable {
    public let group: QuickFindGroup
    public let items: [QuickFindItem]

    public var id: QuickFindGroup { group }

    public init(_ group: QuickFindGroup, _ items: [QuickFindItem]) {
        self.group = group
        self.items = items
    }
}

/// Quick Find's rows for the app's lists, and its search over them.
public enum QuickFind {
    /// The most rows a group shows for a search.
    static let groupLimit = 5
    /// The latest conversations shown before anything is typed.
    static let recentConversations = 3

    // MARK: - Rows

    public static func items(conversations: [Conversation]) -> [QuickFindItem] {
        conversations.filter { !$0.hidden }.map { conversation in
            QuickFindItem(
                .conversation(conversation.threadId),
                title: MessagesFormat.title(conversation),
                subtitle: MessagesFormat.preview(conversation),
                keywords: conversation.recipients.map(\.address)
            )
        }
    }

    public static func items(contacts: [ContactListItem]) -> [QuickFindItem] {
        contacts.filter { !$0.name.isEmpty }.map { contact in
            QuickFindItem(
                .contact(id: contact.contactId, hasPhoto: contact.hasThumbnail),
                title: contact.name,
                keywords: contact.searchTerms
            )
        }
    }

    public static func items(apps: [PhoneAppItem]) -> [QuickFindItem] {
        apps.map { QuickFindItem(.app(packageName: $0.packageName), title: $0.name) }
    }

    public static func items(notifications: [PhoneNotification]) -> [QuickFindItem] {
        notifications.map { notification in
            let app = NotificationsModel.appName(of: notification)
            let title = notification.title ?? ""
            return QuickFindItem(
                .notification(key: notification.key, packageName: notification.packageName),
                title: title.isEmpty ? app : title,
                subtitle: NotificationsModel.preview(of: notification),
                keywords: [app]
            )
        }
    }

    // MARK: - Search

    /// The rows of `candidates` that match `query`: in each group the best matches first and at most
    /// `groupLimit`, and the group with the best match on top. Before anything is typed, the commands
    /// and the latest conversations; the sections, which the sidebar has, wait for a search.
    public static func sections(_ candidates: [QuickFindSection], query: String) -> [QuickFindSection] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            return candidates.compactMap { section in
                switch section.group {
                case .actions: commands(section.items)
                case .messages: section.items.isEmpty ? nil : QuickFindSection(.messages, Array(section.items.prefix(recentConversations)))
                case .contacts, .apps, .notifications: nil
                }
            }
        }

        let tokens = query.split(whereSeparator: \.isWhitespace).map(String.init)
        var found: [(rank: Int, section: QuickFindSection)] = []
        for section in candidates {
            let ranked = section.items.enumerated().compactMap { index, item in
                rank(item, query: query, tokens: tokens).map { (rank: $0, index: index, item: item) }
            }
            // Equal matches keep their list's order, such as newest first.
            let best = ranked.sorted { ($0.rank, $0.index) < ($1.rank, $1.index) }.prefix(groupLimit)
            guard let top = best.first else { continue }
            found.append((top.rank, QuickFindSection(section.group, best.map(\.item))))
        }

        return found.enumerated()
            .sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }
            .map(\.element.section)
    }

    private static func commands(_ items: [QuickFindItem]) -> QuickFindSection? {
        let commands = items.filter { item in
            if case .action(.section) = item.target { false } else { true }
        }
        return commands.isEmpty ? nil : QuickFindSection(.actions, commands)
    }

    /// How well `item` matches, best first: its title starts with the query (0), a word of its title
    /// does (1), its title holds every word (2), or its other text is needed (3). `nil`: no match.
    private static func rank(_ item: QuickFindItem, query: String, tokens: [String]) -> Int? {
        if starts(item.title, with: query) { return 0 }
        if item.title.split(whereSeparator: \.isWhitespace).contains(where: { starts(String($0), with: query) }) { return 1 }
        if tokens.allSatisfy({ item.title.localizedStandardContains($0) }) { return 2 }

        let fields = [item.title, item.subtitle] + item.keywords
        let matches = tokens.allSatisfy { token in
            if fields.contains(where: { $0.localizedStandardContains(token) }) { return true }
            // Digits alone also find a number written with separators.
            guard token.allSatisfy(\.isASCIIDigit) else { return false }
            return item.keywords.contains { $0.filter(\.isASCIIDigit).contains(token) }
        }
        return matches ? 3 : nil
    }

    private static func starts(_ text: String, with prefix: String) -> Bool {
        text.range(of: prefix, options: [.anchored, .caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current) != nil
    }
}

private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}
