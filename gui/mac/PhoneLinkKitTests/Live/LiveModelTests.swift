import Foundation
import PhoneLinkEngine
import Testing
@testable import PhoneLinkKit

@MainActor
@Suite struct LiveModelTests {
    /// What the model reads: whether the phone is in reach, and the time.
    @Observable final class Outside {
        var connected = true
        @ObservationIgnored var now = Date(timeIntervalSince1970: 1_798_656_100)
    }

    private final class Handed { var items: [[LiveItem]] = [] }

    private let hub = EngineEventHub()
    private let navigator = AppNavigator()
    private let notificationsApi = NotificationsApiFake()
    private let filesApi = FileTransferApiFake()
    private let audioApi = AudioApiFake()
    private let statusApi = DeviceStatusApiFake()
    private let outside = Outside()
    private let handed = Handed()
    private let notifications: NotificationsModel
    private let media: MediaControlsModel
    private let model: LiveModel

    init() {
        let outside = outside
        notifications = NotificationsModel(api: notificationsApi, hub: hub, navigator: navigator)
        media = MediaControlsModel(api: audioApi, hub: hub, defaults: MediaTestDefaults(), nowPlaying: NowPlayingFake())
        model = LiveModel(
            notifications: notifications,
            files: FileTransferModel(api: filesApi, hub: hub, open: { _ in }, reveal: { _ in }),
            media: media,
            deviceStatus: DeviceStatusModel(api: statusApi, hub: hub, present: { _ in false }, openSettings: {}),
            isConnected: { outside.connected },
            clock: { outside.now }
        )
        media.usesNowPlaying = false
    }

    private static let sports = "0|com.google|g:1::SUMMARY::sports"
    private static let nowBar = "0|com.samsung|g:google_sports_nowbar_group_key"

    private func note(_ key: String, _ title: String, _ body: String, group: String, live: Bool = false) -> PhoneNotification {
        PhoneNotification(
            key: key, packageName: "com.example", appName: "Example", title: title, subtitle: nil, body: body, conversation: [],
            timeMs: 1_798_656_036_000, pinned: false, openTarget: .notifications, launchSupported: true, isReadOnlyGroupMessage: false,
            reply: nil, actions: [], groupKey: group, liveStyle: live
        )
    }

    private func start(_ list: [PhoneNotification]) {
        notificationsApi.update {
            $0.state = .success(NotificationsState(
                capable: true, appListSupported: true, pcPermission: true, devicePermission: true, sensitivePermission: false,
                sensitivePromptOffered: false, syncing: false, lastUpdatedMs: nil, mutedAllUntilMs: nil, throttlingEnabled: true,
                lowRamDevice: false, setupCompleted: true, postNotificationNeeded: false,
                quietByDefault: false, defaultPreference: AppNotificationFlags(feed: true, banner: true, otherBits: 0)
            ))
            $0.list = .success(list)
        }
        hub.postStarted()
        let handed = handed
        model.onChange = { handed.items.append($0) }
    }

    private func play(_ playing: Bool) {
        audioApi.result = .success(MediaControlsState(
            supported: true, setting: true, notificationsPermission: true, shown: true,
            sessions: [MediaSessionView(id: 1, appName: "Player", title: "Song", artist: "Artist", albumArt: nil, appIcon: nil, playing: playing)],
            selectedId: 1, commanding: false
        ))
        hub.post(.audio(change: .changed))
    }

    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<200 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
    }

    private var match: PhoneNotification { note("google", "Harbor vs Northgate", "", group: Self.sports) }
    private var card: PhoneNotification { note("samsung", "Premier League", "", group: Self.nowBar, live: true) }

    @Test func theMatchShowsOnceAndItsBlankCardNowhere() {
        start([card, match])
        #expect(notifications.notifications.map(\.key) == ["google"])
        #expect(notifications.badgeCount == 1)
        #expect(model.posted.map(\.id) == ["google"])
        #expect(handed.items.last?.map(\.id) == ["google"])
    }

    /// Its banner may still be up.
    @Test func theBlankCardsBannerOpensTheMatch() {
        start([card, match])
        hub.post(.notifications(change: .openRequested(key: "samsung", target: .notifications)))
        #expect(navigator.notificationRequest == "google")
    }

    @Test func aNewScoreIsHandedOn() async {
        start([match])
        notificationsApi.update { $0.list = .success([note("google", "Harbor 1 - 0 Northgate", "12'", group: Self.sports)]) }
        hub.post(.notifications(change: .listChanged))
        await waitUntil { handed.items.count > 1 }
        guard case let .match(match)? = handed.items.last?.first else { Issue.record("no match"); return }
        #expect(match.line == "Harbor 1–0 Northgate")
    }

    @Test func whatPlaysStaysForAWhileAfterAPause() {
        start([])
        play(true)
        model.refresh()
        #expect(model.items.count == 1)

        play(false)
        model.refresh()
        #expect(model.items == [.media(.init(title: "Song", detail: "Artist · Player", playing: false))])

        outside.now += LiveModel.pauseGrace + 1
        model.refresh()
        #expect(model.items.isEmpty)
    }

    @Test func whatNowPlayingShowsIsNotShownTwice() {
        start([])
        play(true)
        media.usesNowPlaying = true
        #expect(model.items.isEmpty)
    }

    /// The window hides it at once; the Live Activities wait, as they could not start again by themselves.
    @Test func aShortLossOfThePhoneEndsNothing() {
        start([match])
        outside.connected = false
        model.refresh()
        #expect(model.posted.isEmpty && model.items.isEmpty)
        #expect(handed.items.last?.count == 1)

        outside.now += LiveModel.lossGrace
        model.refresh()
        #expect(handed.items.last?.isEmpty == true)

        outside.connected = true
        model.refresh()
        #expect(handed.items.last?.count == 1)
    }
}
