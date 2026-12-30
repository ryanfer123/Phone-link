import PhoneLinkKit
import SwiftUI

/// Overview's live part: the matches and other notifications the phone keeps up to date, each opening its
/// notification. Transfers, music and the charge have their place in the sidebar and the header.
struct LiveNow: View {
    let items: [LiveItem]
    let open: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                LiveDot()
                Text("Live now").font(.title3.bold())
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            // One match has the whole width; more share it in pairs, an odd one first.
            if let first = scenes.first, scenes.count % 2 == 1 {
                card(first, .wide)
            }
            ForEach(pairs, id: \.[0].match.key) { pair in
                HStack(spacing: 12) {
                    ForEach(pair, id: \.match.key) { card($0, .narrow) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(items) { item in
                switch item {
                case let .match(match) where match.sides == nil:
                    LiveCard(action: { open(match.key) }) { HeadlineBoard(match: match) }
                case let .notice(notice):
                    LiveCard(action: { open(notice.key) }) { NoticeBoard(notice: notice) }
                case .match, .transfer, .media, .charging:
                    EmptyView()
                }
            }
        }
    }

    private struct Scene {
        let match: LiveMatch
        let scene: MatchScene
    }

    private var scenes: [Scene] {
        items.compactMap { item in
            guard case let .match(match) = item, let scene = MatchScene(match) else { return nil }
            return Scene(match: match, scene: scene)
        }
    }

    private var pairs: [[Scene]] {
        let rest = Array(scenes.dropFirst(scenes.count % 2))
        return stride(from: 0, to: rest.count, by: 2).map { Array(rest[$0..<$0 + 2]) }
    }

    private func card(_ item: Scene, _ size: MatchScoreboard.Size) -> some View {
        LiveCard(scene: item.scene, action: { open(item.match.key) }) {
            MatchBoard(match: item.match, scene: item.scene, size: size)
        }
    }
}

/// A dot that beats; still with Reduce Motion.
private struct LiveDot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(systemName: "circle.fill")
            .font(.system(size: 9))
            .foregroundStyle(.red)
            .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
            .accessibilityHidden(true)
    }
}

private struct LiveCard<Content: View>: View {
    /// The match whose colors it stands on; otherwise it looks like Overview's other cards.
    var scene: MatchScene?
    let action: () -> Void
    @ViewBuilder let content: Content
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            content
                .padding(18)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background {
                    if let scene {
                        MatchField(match: scene, animated: !reduceMotion).clipShape(shape)
                        shape.fill(.white.opacity(hover ? 0.06 : 0))
                    } else {
                        shape.fill(.primary.opacity(hover ? 0.075 : 0.035))
                    }
                }
                .overlay { shape.strokeBorder(scene == nil ? Color.primary.opacity(hover ? 0.16 : 0.08) : .white.opacity(hover ? 0.3 : 0.14)) }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressedCard())
        .onHover { hover = $0 }
        .animation(.smooth(duration: 0.2), value: hover)
        .help("Show in Notifications")
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var shape: some InsettableShape { RoundedRectangle(cornerRadius: 15, style: .continuous) }
}

/// Gives a little under the pointer.
private struct PressedCard: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

/// The match as a scoreboard, under what the phone calls it and how old it is.
private struct MatchBoard: View {
    let match: LiveMatch
    let scene: MatchScene
    let size: MatchScoreboard.Size
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: size == .wide ? 14 : 12) {
            HStack(spacing: 8) {
                PhoneAppIcon(packageName: match.packageName, size: 20)
                Text(verbatim: match.competition ?? String(localized: "Live match"))
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if size == .wide {
                    UpdatedText(date: match.updated, onField: true)
                } else {
                    Text(verbatim: NotificationTimeText.short(match.updated))
                        .font(.callout)
                        .foregroundStyle(.white.opacity(0.88))
                        .fixedSize()
                        .accessibilityLabel(Text("Updated \(NotificationTimeText.short(match.updated))"))
                }
            }
            MatchScoreboard(match: scene, size: size, animated: !reduceMotion)
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .foregroundStyle(.white)
    }
}

/// A match the phone words in a way that names no sides.
private struct HeadlineBoard: View {
    let match: LiveMatch

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                PhoneAppIcon(packageName: match.packageName, size: 20)
                Text(verbatim: match.competition ?? String(localized: "Live match")).fontWeight(.semibold).lineLimit(1)
                Spacer(minLength: 8)
                UpdatedText(date: match.updated)
            }
            Text(verbatim: match.headline).font(.title2.bold()).lineLimit(2)
            if !match.detail.isEmpty {
                Text(verbatim: match.detail).foregroundStyle(.secondary).lineLimit(2)
            }
        }
    }
}

private struct NoticeBoard: View {
    let notice: LiveItem.Notice

    var body: some View {
        HStack(spacing: 12) {
            PhoneAppIcon(packageName: notice.packageName, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: notice.title).font(.headline).lineLimit(1)
                Text(verbatim: notice.detail).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 8)
            UpdatedText(date: notice.updated)
        }
    }
}

/// When the phone last wrote it: what is shown is as old as that.
private struct UpdatedText: View {
    let date: Date
    var onField = false

    var body: some View {
        Text("Updated \(NotificationTimeText.short(date))")
            .font(.callout)
            .foregroundStyle(onField ? AnyShapeStyle(.white.opacity(0.88)) : AnyShapeStyle(.secondary))
            .fixedSize()
    }
}

extension MatchScene {
    /// `nil` when the phone words the match in a way that names no sides.
    init?(_ match: LiveMatch) {
        guard let sides = match.sides else { return nil }
        let teams = sides.teams
        self.init(
            home: Self.side(sides.home, teams.home, sides.score?.home),
            away: Self.side(sides.away, teams.away, sides.score?.away),
            stage: match.stage,
            played: match.played,
            odds: match.odds.map { .init(forHome: $0.forHome, chance: $0.chance, label: String(localized: "chance of winning")) },
            remark: match.remark
        )
    }

    private static func side(_ name: String, _ team: LiveTeam, _ score: String?) -> Side {
        Side(name: name, code: team.code, color: team.color, second: team.second, pattern: .init(rawValue: team.pattern.rawValue) ?? .plain, score: score)
    }
}
