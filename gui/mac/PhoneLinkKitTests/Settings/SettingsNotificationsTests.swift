import Foundation
import Testing
import PhoneLinkEngine
@testable import PhoneLinkKit

/// Settings › Notifications: what keeps alerts from showing, and undoing it there.
@MainActor
struct SettingsNotificationsTests {
    private let api = PausedNotificationsApi(noPointer: .init())
    private let model: SettingsModel
    private let hub = EngineEventHub()

    init() {
        // Only the notifications change here, so no other feature is read.
        model = SettingsModel(
            notifications: api,
            messaging: MessagingApi(noPointer: .init()),
            contacts: ContactsApi(noPointer: .init()),
            calling: CallingApi(noPointer: .init()),
            photos: PhotosApi(noPointer: .init()),
            clipboard: ClipboardApi(noPointer: .init()),
            deviceStatus: DeviceStatusApi(noPointer: .init()),
            phone: OnePhoneApi(noPointer: .init()),
            hub: hub,
            defaults: MemoryDefaults()
        )
        model.setNotificationsPaneVisible(true)
        hub.post(.notifications(change: .stateChanged))
        hub.post(.notifications(change: .settingsChanged))
    }

    @Test func resumeEndsThePauseOfAllNotifications() throws {
        #expect(try #require(model.pausedUntilText).hasPrefix("Paused until "))
        model.pausesAllNotifications = false
        #expect(api.calls == ["setMuteAll(false)"])
        #expect(model.pausedUntilText == nil && model.failure == nil)
    }

    @Test func unmuteEndsOneAppsMute() throws {
        let muted = try #require(model.notificationApps.first)
        #expect(muted.name == "Chat" && muted.mutedText?.hasPrefix("Muted until ") == true)
        model.unmute(packageName: "com.example.chat")
        #expect(api.calls == ["unmuteApp(com.example.chat)"])
        #expect(model.notificationApps.first?.mutedText == nil)
        #expect(model.pausedUntilText != nil, "the pause of all is another thing")

        model.unmute(packageName: "com.example.unknown")
        #expect(api.calls.count == 1)
    }

    @Test func anUnmuteThatFailsNamesTheApp() {
        api.error = .UnknownItem(what: "app")
        model.unmute(packageName: "com.example.chat")
        #expect(model.failure?.title == "Couldn't Unmute Chat")
        #expect(model.notificationApps.first?.mutedText != nil)
    }

    @Test func aRequestDeniedForGoodSendsTheUserToThePhonesSettings() throws {
        let denied = try #require(UserText.failure(.denied))
        let forGood = try #require(UserText.failure(.permanentlyDenied))
        #expect(denied.contains("try again") && !denied.contains("settings"))
        #expect(forGood.contains("your phone's settings"))
    }
}

/// Kept in memory only: a suite of its own would leave a file in `~/Library/Preferences`.
private final class MemoryDefaults: UserDefaults, @unchecked Sendable {
    private var values: [String: Any] = [:]

    init() {
        super.init(suiteName: nil)!
    }

    override func object(forKey defaultName: String) -> Any? { values[defaultName] }
    override func dictionary(forKey defaultName: String) -> [String: Any]? { values[defaultName] as? [String: Any] }
    override func set(_ value: Any?, forKey defaultName: String) { values[defaultName] = value }
}

/// One app, muted, while all notifications are paused.
private final class PausedNotificationsApi: NotificationsApi, @unchecked Sendable {
    var calls: [String] = []
    var error: FeatureApiError?
    private var pausedUntilMs: Int64? = future
    private var mutedUntilMs: Int64? = future

    private static let future = Int64(Date.now.addingTimeInterval(3_600).timeIntervalSince1970 * 1_000)
    private static let shown = AppNotificationFlags(feed: true, banner: true, otherBits: 0)

    override func state() throws -> NotificationsState {
        NotificationsState(
            capable: true, appListSupported: true, pcPermission: true, devicePermission: true,
            sensitivePermission: false, sensitivePromptOffered: false, syncing: false, lastUpdatedMs: nil,
            mutedAllUntilMs: pausedUntilMs, throttlingEnabled: false, lowRamDevice: false, setupCompleted: true,
            postNotificationNeeded: false, quietByDefault: false, defaultPreference: Self.shown
        )
    }

    override func list() throws -> [PhoneNotification] {
        [PhoneNotification(
            key: "chat", packageName: "com.example.chat", appName: "Chat", title: "Hello", subtitle: nil, body: "Hi",
            conversation: [], timeMs: 1, pinned: false, openTarget: .notifications, launchSupported: false,
            isReadOnlyGroupMessage: false, reply: nil, actions: []
        )]
    }

    override func appSetting(packageName: String) throws -> AppNotificationSetting {
        AppNotificationSetting(packageName: packageName, flags: Self.shown, mutedUntilMs: mutedUntilMs)
    }

    override func setMuteAll(on: Bool) throws {
        calls.append("setMuteAll(\(on))")
        if !on { pausedUntilMs = nil }
    }

    override func unmuteApp(packageName: String) throws {
        if let error { throw error }
        calls.append("unmuteApp(\(packageName))")
        mutedUntilMs = nil
    }
}

private final class OnePhoneApi: PhoneApi, @unchecked Sendable {
    override func info() throws -> PhoneInfo {
        PhoneInfo(
            id: "phone", name: "Test Phone", manufacturer: nil, model: nil, osVersion: nil, connected: true,
            allFeaturesDisabled: false, needsLinkToWindowsUpdate: false, needsAppUpdate: false
        )
    }
}
