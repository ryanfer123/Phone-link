import Foundation
import Observation

/// What is live now, for Overview, the menu bar extra and macOS's Live Activities: read from the models
/// that hold it, so it changes when they do, and by the clock where only time ends it.
@MainActor
@Observable
public final class LiveModel {
    /// Called with everything live, now and after every change (set by the app).
    @ObservationIgnored public var onChange: @MainActor ([LiveItem]) -> Void = { _ in } {
        didSet { follow() }
    }

    private let notifications: NotificationsModel
    private let files: FileTransferModel
    private let media: MediaControlsModel
    private let deviceStatus: DeviceStatusModel
    private let isConnected: () -> Bool
    private let clock: () -> Date

    /// The time the items were last told apart by.
    private var now: Date
    /// When what plays was paused: it stays for a while, as it is often taken up again.
    private var pausedAt: Date?
    @ObservationIgnored private var wasPlaying = false
    @ObservationIgnored private var wake: Task<Void, Never>?
    @ObservationIgnored private var following = 0

    /// When the phone went out of reach. What was handed on stays for a while: most of these end in
    /// seconds, and macOS lets a Live Activity start again only while a window is open.
    @ObservationIgnored private var lostAt: Date?

    static let pauseGrace: TimeInterval = 5 * 60
    static let lossGrace: TimeInterval = 2 * 60

    public init(
        notifications: NotificationsModel,
        files: FileTransferModel,
        media: MediaControlsModel,
        deviceStatus: DeviceStatusModel,
        isConnected: @escaping () -> Bool,
        clock: @escaping () -> Date = { .now }
    ) {
        self.notifications = notifications
        self.files = files
        self.media = media
        self.deviceStatus = deviceStatus
        self.isConnected = isConnected
        self.clock = clock
        now = clock()
        follow()
    }

    /// The matches and other live notifications of the phone: what the window shows nowhere else. None
    /// while the phone is out of reach: nothing says then whether they still go on.
    public var posted: [LiveItem] {
        guard isConnected(), notifications.content == .list else { return [] }
        return LiveItems.posted(in: notifications.notifications, cards: notifications.cards, now: now)
    }

    public var transfers: [LiveItem] {
        guard isConnected() else { return [] }
        return LiveItems.transfers(files.transfers)
    }

    /// Everything live, the most telling first.
    public var items: [LiveItem] {
        guard isConnected() else { return [] }
        return posted + transfers + [playing, LiveItems.charging(deviceStatus.status)].compactMap(\.self)
    }

    /// What plays on the phone, and for a while after it was paused. Not while macOS's Now Playing
    /// shows it already.
    private var playing: LiveItem? {
        guard media.isShown, !media.usesNowPlaying, let session = media.selected else { return nil }
        guard session.playing || pausedAt.map({ now.timeIntervalSince($0) < Self.pauseGrace }) == true else { return nil }
        return .media(.init(title: session.title, detail: session.subtitle, playing: session.playing, cover: session.cover))
    }

    /// Hands the items on again: whether they are wanted has changed.
    public func refresh() {
        follow()
    }

    /// Hands the items on, and comes back when one of the values they are read from changes.
    private func follow() {
        following += 1
        let turn = following
        now = clock()
        notePause()

        let items = withObservationTracking {
            _ = media.selected?.playing
            return self.items
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.following == turn else { return }
                self.follow()
            }
        }
        lostAt = isConnected() ? nil : lostAt ?? now
        if lostAt.map({ now.timeIntervalSince($0) >= Self.lossGrace }) != false {
            onChange(items)
        }
        wake(for: items)
    }

    private func notePause() {
        let playing = media.isShown ? media.selected?.playing : nil
        if playing == false, wasPlaying {
            pausedAt = now
        } else if playing != false, pausedAt != nil {
            pausedAt = nil
        }
        wasPlaying = playing == true
    }

    private func wake(for items: [LiveItem]) {
        wake?.cancel()
        let ends = [LiveItems.expiry(of: items), pausedAt?.addingTimeInterval(Self.pauseGrace),
                    lostAt?.addingTimeInterval(Self.lossGrace)].compactMap(\.self).filter { $0 > now }
        guard let next = ends.min() else { return }
        let wait = next.timeIntervalSince(now) + 1
        wake = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            if !Task.isCancelled { self?.follow() }
        }
    }
}
