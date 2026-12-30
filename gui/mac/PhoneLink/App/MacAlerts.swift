import AppKit
import Observation
@preconcurrency import UserNotifications

/// System authorization is independent of the phone's notification listener.
@MainActor @Observable
final class MacAlerts {
    private(set) var allowed: Bool?
    private(set) var banners = false
    private(set) var testing = false
    private(set) var testDelivered: Bool?
    private(set) var phoneDelivery = false
    private let launched = Date()
    private let testID = "mac-alert-check"

    func refresh() async {
        let center = UNUserNotificationCenter.current()
        let options = await center.notificationSettings()
        let allowed = options.authorizationStatus == .authorized || options.authorizationStatus == .provisional
        let banners = options.alertSetting == .enabled && options.alertStyle != .none
        // Settings asks every few seconds: only a change is one.
        if self.allowed != allowed { self.allowed = allowed }
        if self.banners != banners { self.banners = banners }
    }

    func observeDelivery() async {
        let items = await UNUserNotificationCenter.current().deliveredNotifications()
        if items.contains(where: { $0.date >= launched && $0.request.identifier.hasPrefix("notifications/")
            && !$0.request.identifier.contains(":paused/") && !$0.request.identifier.contains(":reply-failed/") }) {
            phoneDelivery = true
        }
    }

    func test() async {
        guard !testing else { return }
        testing = true
        defer { testing = false }
        await refresh()
        guard allowed == true else { testDelivered = false; return }
        let center = UNUserNotificationCenter.current()
        let note = UNMutableNotificationContent()
        note.title = String(localized: "Mac notification test")
        note.body = String(localized: "This alert came from Phone Link on your Mac. Phone alerts are checked separately.")
        let identifier = testID + "-" + UUID().uuidString
        do {
            try await center.add(UNNotificationRequest(identifier: identifier, content: note, trigger: nil))
            // Notification Center may index a delivered notification asynchronously.
            for _ in 0..<12 {
                try await Task.sleep(for: .milliseconds(400))
                if await center.deliveredNotifications().contains(where: { $0.request.identifier == identifier }) {
                    testDelivered = true
                    return
                }
            }
            testDelivered = false
        } catch { testDelivered = false }
    }

    func openSettings() {
        guard let id = Bundle.main.bundleIdentifier,
              let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=" + id)
        else { return }
        NSWorkspace.shared.open(url)
    }
}
