import ActivityKit
import Foundation
import PhoneLinkKit

private let log = AppLog(category: "live-activities")

/// Keeps macOS's Live Activities in step with what is live. macOS starts one only while the app has a
/// window open; one that was refused for that reason starts when a window opens (`retry`). It can be
/// changed and ended at any time.
@available(macOS 27.3, *)
@MainActor
final class LiveActivities {
    private typealias LiveActivity = Activity<PhoneLiveAttributes>
    private typealias State = PhoneLiveAttributes.ContentState

    private struct Shown {
        let activity: LiveActivity
        var state: State
    }

    private var wanted: [(id: String, state: State)] = []
    private var shown: [String: Shown] = [:]
    /// Refused while no window was open.
    private var waiting: Set<String> = []
    /// Not started again while they last: the user removed them from the menu bar, or macOS takes none.
    private var declined: Set<String> = []
    private var worker: Task<Void, Never>?

    /// Changes no more often than this: a transfer reports far more than anyone can read.
    private static let pace: Duration = .seconds(1)

    /// Ends what an earlier run of the app left behind.
    init() {
        let left = LiveActivity.activities.map(\.id)
        guard !left.isEmpty else { return }
        Task { await Self.end(left) }
    }

    func show(_ items: [LiveItem]) {
        wanted = items.enumerated().map { ($1.id, Self.state(of: $1)) }
        let live = Set(wanted.map(\.id))
        waiting.formIntersection(live)
        declined.formIntersection(live)
        work()
    }

    /// A window opened: macOS now starts what it refused, once it counts the app as visible.
    func retry() {
        guard !waiting.isEmpty else { return }
        Task {
            try? await Task.sleep(for: Self.pace)
            waiting = []
            work()
        }
    }

    /// Ends all of them, for quitting: without the app nothing would keep them true.
    func end() async {
        wanted = []
        worker?.cancel()
        let left = shown.values.map(\.activity.id)
        shown = [:]
        await Self.end(left)
    }

    private func work() {
        guard worker == nil else { return }
        worker = Task {
            while await step() {
                try? await Task.sleep(for: Self.pace)
            }
            worker = nil
        }
    }

    /// Brings the activities to what is wanted now; `false` when they already were.
    private func step() async -> Bool {
        var changed = false
        for (id, entry) in shown where !wanted.contains(where: { $0.id == id }) {
            shown[id] = nil
            await Self.end([entry.activity.id])
            changed = true
        }

        for (index, item) in wanted.enumerated() {
            let content = ActivityContent(state: item.state, staleDate: nil, relevanceScore: Double(100 - index))
            if let entry = shown[item.id] {
                switch entry.activity.activityState {
                case .ended, .dismissed:
                    shown[item.id] = nil
                    declined.insert(item.id)
                default:
                    guard entry.state != item.state else { continue }
                    shown[item.id]?.state = item.state
                    await Self.update(entry.activity.id, content)
                    changed = true
                }
            } else if !waiting.contains(item.id), !declined.contains(item.id) {
                start(item.id, item.state, content)
                changed = true
            }
        }
        return changed
    }

    // An activity cannot leave the main actor, and its calls run off it: they find it by its id.

    private nonisolated static func end(_ ids: [String]) async {
        for activity in LiveActivity.activities where ids.contains(activity.id) {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private nonisolated static func update(_ id: String, _ content: ActivityContent<State>) async {
        for activity in LiveActivity.activities where activity.id == id {
            await activity.update(content)
        }
    }

    private func start(_ id: String, _ state: State, _ content: ActivityContent<State>) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            waiting.insert(id)
            return
        }
        do {
            shown[id] = Shown(activity: try LiveActivity.request(attributes: PhoneLiveAttributes(id: id), content: content), state: state)
        } catch ActivityAuthorizationError.visibility {
            waiting.insert(id)
        } catch {
            log.error("live activity not started: \(error: error)")
            declined.insert(id)
        }
    }

    // MARK: - What each shows

    private static func state(of item: LiveItem) -> State {
        switch item {
        case let .match(match):
            let title = match.competition ?? String(localized: "Live match")
            guard var scene = MatchScene(match) else {
                return state("sportscourt.fill", .green, match.headline, match.detail)
            }
            // The names are no longer than 40 characters (`LiveMatch`).
            scene.remark = cut(scene.remark, 160)
            var state = state("sportscourt.fill", .green, title, "")
            state.match = scene
            state.spoken = cut(match.line, 120)
            return state
        case let .notice(notice):
            return state("dot.radiowaves.left.and.right", .orange, notice.title, notice.detail)
        case let .transfer(transfer):
            let percent = transfer.fraction.map { Int($0 * 100) }
            return state(
                transfer.sending ? "arrow.up" : "arrow.down", .blue, transfer.title, transfer.detail,
                value: percent.map { "\($0)%" } ?? "", progress: percent.map { Double($0) / 100 }
            )
        case let .media(media):
            var state = state(media.playing ? "music.note" : "pause.fill", .pink, media.title, cut(media.detail, 80))
            state.cover = media.cover
            return state
        case let .charging(percent):
            return state(
                "bolt.fill", .green, String(localized: "Phone charging"), "",
                value: "\(percent)%", progress: Double(percent) / 100
            )
        }
    }

    private static func state(
        _ symbol: String, _ tint: PhoneLiveAttributes.Tint, _ title: String, _ detail: String, value: String = "", progress: Double? = nil
    ) -> State {
        State(
            symbol: symbol, tint: tint, title: cut(title, 80), detail: cut(detail, 200), value: value, progress: progress, match: nil, cover: nil,
            spoken: cut([title, value].filter { !$0.isEmpty }.joined(separator: ", "), 120)
        )
    }

    /// macOS takes 4 KB for all of it.
    private static func cut(_ text: String, _ length: Int) -> String {
        text.count > length ? text.prefix(length - 1) + "…" : text
    }
}
