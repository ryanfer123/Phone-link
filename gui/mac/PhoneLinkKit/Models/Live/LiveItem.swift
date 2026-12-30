import Foundation
import PhoneLinkEngine

/// Something under way on the phone, or between it and this Mac, that is worth a glance until it ends.
public enum LiveItem: Identifiable, Equatable, Sendable {
    case match(LiveMatch)
    case notice(Notice)
    case transfer(Transfer)
    case media(Media)
    /// The phone charges: the battery's level in percent.
    case charging(Int)

    /// A notification the phone itself shows as live (a delivery, a ride, a timer), as far as it says
    /// anything.
    public struct Notice: Equatable, Sendable {
        public let key: String
        public let packageName: String
        public let title: String
        public let detail: String
        public let updated: Date
    }

    /// Files on their way to or from the phone.
    public struct Transfer: Equatable, Sendable {
        public let sending: Bool
        public let title: String
        public let detail: String
        /// `nil` until its size is known.
        public let fraction: Double?
    }

    /// What plays on the phone.
    public struct Media: Equatable, Sendable {
        public let title: String
        public let detail: String
        public let playing: Bool
        /// The cover as a small JPEG, for the Live Activity.
        public var cover: Data?
    }

    public var id: String {
        switch self {
        case let .match(match): match.key
        case let .notice(notice): notice.key
        case let .transfer(transfer): transfer.sending ? "transfer.send" : "transfer.receive"
        case .media: "media"
        case .charging: "charging"
        }
    }

    /// The phone's notification it is read from.
    public var notificationKey: String? {
        switch self {
        case let .match(match): match.key
        case let .notice(notice): notice.key
        case .transfer, .media, .charging: nil
        }
    }
}

public enum LiveItems {
    /// A live notification without news for this long no longer counts as live.
    static let noticeLifetime: TimeInterval = 8 * 60 * 60

    /// The live ones among the phone's notifications, the last written first.
    static func posted(in list: [PhoneNotification], cards: [LiveMatch.Card], now: Date) -> [LiveItem] {
        list.compactMap { notification -> (LiveItem, Date)? in
            guard notification.openTarget == .notifications else { return nil }
            if LiveMatch.isSports(notification) {
                let card = cards.first { $0.matchKey == notification.key }
                guard let match = LiveMatch(notification, competition: card?.competition),
                      now.timeIntervalSince(match.updated) < LiveMatch.lifetime
                else { return nil }
                return (.match(match), match.updated)
            }

            let detail = NotificationsModel.preview(of: notification)
            let updated = NotificationTimeText.date(ofUnixMs: notification.timeMs)
            guard notification.liveStyle, !detail.isEmpty, now.timeIntervalSince(updated) < noticeLifetime else { return nil }
            let app = NotificationsModel.appName(of: notification)
            let title = notification.title ?? ""
            return (
                .notice(.init(
                    key: notification.key,
                    packageName: notification.packageName,
                    title: title.isEmpty ? app : title,
                    detail: detail,
                    updated: updated
                )),
                updated
            )
        }
        .sorted { $0.1 > $1.1 }
        .map(\.0)
    }

    /// When the first of `items` stops counting as live by age alone.
    static func expiry(of items: [LiveItem]) -> Date? {
        items.compactMap { item in
            switch item {
            case let .match(match): match.updated.addingTimeInterval(LiveMatch.lifetime)
            case let .notice(notice): notice.updated.addingTimeInterval(noticeLifetime)
            case .transfer, .media, .charging: nil
            }
        }.min()
    }

    static func transfers(_ transfers: FileTransfers) -> [LiveItem] {
        var items: [LiveItem] = []
        if let send = transfers.send {
            items.append(.transfer(transfer(sending: true, names: send.fileNames, done: send.bytesDone, total: send.bytesTotal)))
        }
        if let receive = transfers.receive {
            items.append(.transfer(transfer(sending: false, names: receive.fileNames, done: receive.bytesDone, total: receive.bytesTotal)))
        }
        return items
    }

    private static func transfer(sending: Bool, names: [String], done: UInt64, total: UInt64) -> LiveItem.Transfer {
        let direction = sending ? String(localized: "Sending to your phone") : String(localized: "Receiving from your phone")
        let title = switch names.count {
        case 0: direction
        case 1: names[0]
        default: String(localized: "\(names.count) files")
        }
        return .init(
            sending: sending,
            title: title,
            detail: names.isEmpty ? "" : direction,
            fraction: total > 0 ? min(Double(done) / Double(total), 1) : nil
        )
    }

    /// Charging, until the battery is full.
    static func charging(_ status: PhoneStatus?) -> LiveItem? {
        guard let status, status.live, case let .level(percent, charging, _) = status.battery, charging, percent < 100 else { return nil }
        return .charging(Int(percent))
    }
}
