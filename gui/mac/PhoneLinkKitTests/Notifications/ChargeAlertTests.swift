import Foundation
import PhoneLinkEngine
import Testing
@testable import PhoneLinkKit

struct ChargeTrackerTests {
    /// The readings (percent, charging) at which an alert at `level` fires.
    private func alerts(at level: Int, _ readings: [(Int, Bool)]) -> [Int] {
        var tracker = ChargeTracker()
        return readings.enumerated().compactMap { index, reading in
            tracker.reaches(level, percent: reading.0, charging: reading.1) ? index : nil
        }
    }

    @Test func alertsOnceWhenTheLevelIsReached() {
        #expect(alerts(at: 80, [(78, true), (79, true), (80, true), (81, true), (100, true)]) == [2])
    }

    @Test func aPhoneAlreadyChargedSaysNothing() {
        #expect(alerts(at: 80, [(90, true), (91, true)]).isEmpty)
    }

    @Test func aPhoneThatIsNotChargingSaysNothing() {
        #expect(alerts(at: 80, [(79, false), (80, false)]).isEmpty)
    }

    @Test func batteryProtectionMayEndChargingInTheSameUpdate() {
        #expect(alerts(at: 80, [(78, true), (79, true), (80, false)]) == [2])
    }

    @Test func aPhoneHeldAtItsLimitAlertsOnce() {
        #expect(alerts(at: 80, [(79, true), (80, true), (79, false), (80, true), (78, false), (80, true)]) == [1])
    }

    @Test func theNextChargeAlertsAgain() {
        #expect(alerts(at: 80, [(79, true), (80, true), (60, false), (61, true), (80, true)]) == [1, 4])
    }

    @Test func aSavedChargingReadingDoesNotCount() {
        #expect(alerts(at: 80, [(70, true), (70, true), (85, false)]).isEmpty)
        #expect(alerts(at: 80, [(94, false), (31, true), (80, true)]) == [2])
    }

    @Test func aSavedReadingAfterReconnectingDoesNotCount() {
        var tracker = ChargeTracker()
        _ = tracker.reaches(80, percent: 60, charging: true)
        _ = tracker.reaches(80, percent: 61, charging: true)
        tracker.phoneLeft()
        _ = tracker.reaches(80, percent: 61, charging: true)
        let alerted = tracker.reaches(80, percent: 85, charging: false)
        #expect(!alerted)
    }

    @Test func aNewLevelStartsOver() {
        var tracker = ChargeTracker()
        _ = tracker.reaches(100, percent: 85, charging: true)
        let alerted = tracker.reaches(80, percent: 86, charging: true)
        #expect(!alerted)
    }

    @Test func chargingBeforeThePhoneLeftDoesNotCount() {
        var tracker = ChargeTracker()
        _ = tracker.reaches(80, percent: 60, charging: true)
        tracker.phoneLeft()
        let alerted = tracker.reaches(80, percent: 82, charging: false)
        #expect(!alerted)
    }
}

@MainActor
struct ChargeAlertTests {
    private let log = PostLog()
    private let defaults = MemoryDefaults()

    private func status(_ percent: Int32, charging: Bool = true, live: Bool = true) -> PhoneStatus {
        PhoneStatus(
            live: live,
            battery: .level(percent: percent, charging: charging, powerSave: false),
            cellular: .unknown,
            wifi: .unknown,
            bluetooth: .unknown,
            mobileData: nil,
            metered: false,
            doNotDisturb: nil,
            ringer: nil,
            ringMyPhone: nil
        )
    }

    @Test func offUntilALevelIsChosen() {
        let alert = ChargeAlert(notifier: log, defaults: defaults)
        alert.statusChanged(status(79), phoneId: "a", phoneName: "S26")
        alert.statusChanged(status(100), phoneId: "a", phoneName: "S26")
        #expect(log.posted.isEmpty)
    }

    @Test func postsWithThePhonesNameAndLevel() {
        defaults.set(80, forKey: PreferenceKeys.chargeAlertLevel)
        let alert = ChargeAlert(notifier: log, defaults: defaults)
        alert.statusChanged(status(79), phoneId: "a", phoneName: "S26")
        alert.statusChanged(status(80), phoneId: "a", phoneName: "S26")
        #expect(log.posted.map(\.id) == [ChargeAlert.notificationID])
        #expect(log.posted.first?.title == "S26 Is Charged to 80%")
        #expect(log.posted.first?.alert == true)
    }

    @Test func anotherPhoneStartsOverAndAStaleStatusIsIgnored() {
        defaults.set(80, forKey: PreferenceKeys.chargeAlertLevel)
        let alert = ChargeAlert(notifier: log, defaults: defaults)
        alert.statusChanged(status(79), phoneId: "a", phoneName: "S26")
        alert.statusChanged(status(85, live: false), phoneId: "a", phoneName: "S26")
        alert.statusChanged(status(85), phoneId: "b", phoneName: "Tab")
        #expect(log.posted.isEmpty)
    }
}

private final class PostLog: SystemNotifier, @unchecked Sendable {
    private let lock = NSLock()
    private var notifications: [SystemNotification] = []

    var posted: [SystemNotification] { lock.withLock { notifications } }

    func post(notification: SystemNotification) throws { lock.withLock { notifications.append(notification) } }
    func withdraw(ids: [String]) throws {}
    func isAuthorized() -> Bool { true }
}

/// Keeps the one value the alert reads in memory, so the test writes no preferences file.
private final class MemoryDefaults: UserDefaults, @unchecked Sendable {
    private var values: [String: Int] = [:]

    override func set(_ value: Int, forKey key: String) { values[key] = value }
    override func integer(forKey key: String) -> Int { values[key] ?? 0 }
}
