import Foundation
import PhoneLinkEngine

private let log = AppLog(category: "device-status")

/// Decides when the phone has charged to a level: once each time it reaches the level from below.
///
/// Samsung's battery protection stops charging at 80–95%, and the phone may stop reporting that it
/// charges in the same update that reports the level. So a phone that was charging at the reading
/// before counts too, unless that reading may be the one saved from an earlier connection: the engine
/// shows it until the phone sends its first.
struct ChargeTracker: Equatable {
    /// How far the battery must fall after an alert before the next one, so a phone held at its
    /// limit, which drops and recharges a percent or two, alerts once.
    static let rearmDrop = 5

    private var level: Int?
    private var armed = false
    private var fired = false
    private var wasCharging = false
    /// The first reading of this connection, which may be a saved one, until another replaces it.
    private var first: Reading?
    private var heardFromPhone = false

    private struct Reading: Equatable {
        let percent: Int
        let charging: Bool
    }

    /// The phone went away: whether it was charging says nothing about its next reading.
    mutating func phoneLeft() {
        wasCharging = false
        first = nil
        heardFromPhone = false
    }

    /// Whether this reading reaches `level` percent. A new level starts over.
    mutating func reaches(_ level: Int, percent: Int, charging: Bool) -> Bool {
        if self.level != level {
            self = ChargeTracker()
            self.level = level
        }
        let reading = Reading(percent: percent, charging: charging)
        if first == nil {
            first = reading
        } else if reading != first {
            heardFromPhone = true
        }
        defer { wasCharging = heardFromPhone && charging }

        guard percent >= level else {
            if !fired || percent <= level - Self.rearmDrop {
                armed = true
                fired = false
            }
            return false
        }

        guard armed, charging || wasCharging else { return false }
        armed = false
        fired = true
        return true
    }
}

/// The "phone is charged" alert: posts a notification on this Mac when the phone's battery reaches
/// the level the user chose. Off until they choose one.
@MainActor
public final class ChargeAlert {
    /// The levels offered, in percent. Below 100 for phones whose battery protection stops there.
    public nonisolated static let levels = [80, 90, 100]
    /// The app's own notification: the engine routes ids by their first part, and none of its features
    /// is named `mac`, so the app handles its click.
    public nonisolated static let notificationID = "mac/phone-charged"

    private var tracker = ChargeTracker()
    private var phoneId: String?
    private let defaults: UserDefaults
    private let notifier: any SystemNotifier

    public init(notifier: any SystemNotifier, defaults: UserDefaults = .standard) {
        self.notifier = notifier
        self.defaults = defaults
    }

    /// Takes the phone's status after every change. A phone that is away has none to judge.
    public func statusChanged(_ status: PhoneStatus?, phoneId: String?, phoneName: String?) {
        if phoneId != self.phoneId {
            self.phoneId = phoneId
            tracker = ChargeTracker()
        }

        let level = defaults.integer(forKey: PreferenceKeys.chargeAlertLevel)
        guard Self.levels.contains(level) else {
            tracker = ChargeTracker()
            return
        }
        guard let status, status.live, case let .level(percent, charging, _) = status.battery else {
            tracker.phoneLeft()
            return
        }
        guard tracker.reaches(level, percent: Int(percent), charging: charging) else { return }
        post(percent: Int(percent), phoneName: phoneName ?? String(localized: "Your Phone"))
    }

    private func post(percent: Int, phoneName: String) {
        let notification = SystemNotification(
            id: Self.notificationID,
            threadId: nil,
            title: percent >= 100 ? String(localized: "\(phoneName) Is Fully Charged") : String(localized: "\(phoneName) Is Charged to \(percent)%"),
            subtitle: nil,
            body: String(localized: "You can unplug it now."),
            alert: true,
            actions: [],
            userInfo: [:],
            image: nil
        )
        do {
            try notifier.post(notification: notification)
        } catch {
            log.error("charged alert not posted: \(error: error)")
        }
    }
}
