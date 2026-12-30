import Foundation
import PhoneLinkEngine

/// A match the phone follows, read from Google's sports notification: who plays, the score once there is
/// one, and what else it says. Samsung's own card of the same match arrives with its title alone (the
/// competition), so it is folded into this one.
public struct LiveMatch: Equatable, Sendable {
    /// The notification it is read from.
    public let key: String
    public let packageName: String
    /// Both sides; `nil` when the notification words the match in a way not known here: `headline` then
    /// stands for it.
    public let sides: Sides?
    public let headline: String
    /// What it says beside the sides: the stage, the odds, the minute.
    public let detail: String
    /// Where the match stands, out of `detail`: "67'", "Half-time".
    public let stage: String?
    /// Who is expected to win, out of `detail`.
    public let odds: Odds?
    /// What `detail` says besides `stage` and `odds`.
    public let remark: String
    /// How much of a 90-minute match is played, 0–1; `nil` when the phone tells no minute, or more than 90.
    public let played: Double?
    /// The competition, when the phone's own card of the match names it.
    public let competition: String?
    /// When the phone last wrote it.
    public let updated: Date

    public struct Sides: Equatable, Sendable {
        public let home: String
        public let away: String
        /// `nil` before the start, or while the notification gives none.
        public let score: Score?

        /// How each side is drawn.
        public var teams: (home: LiveTeam, away: LiveTeam) { LiveTeam.pair(home: home, away: away) }
    }

    /// One side's chance of winning, 0–1: the rest is the other side's and the draw's.
    public struct Odds: Equatable, Sendable {
        public let forHome: Bool
        public let chance: Double
    }

    public struct Score: Equatable, Sendable {
        public let home: String
        public let away: String
    }

    /// The match in one line: "Man Utd 2–1 Sunderland", "Man Utd vs Sunderland".
    public var line: String {
        guard let sides else { return headline }
        let between = sides.score.map { "\($0.home)–\($0.away)" } ?? "vs"
        return "\(sides.home) \(between) \(sides.away)"
    }

    /// A match without news for this long is over, or its phone is out of reach.
    static let lifetime: TimeInterval = 3 * 60 * 60

    /// The phone's sports notifications, by the group Google puts them in.
    static func isSports(_ notification: PhoneNotification) -> Bool {
        notification.groupKey?.hasSuffix("::SUMMARY::sports") == true
    }

    /// Samsung's card of a match (its Now Bar), which reaches this Mac with a title and nothing else.
    static func isBlankCard(_ notification: PhoneNotification) -> Bool {
        notification.liveStyle && notification.groupKey?.contains("sports") == true
            && notification.body.isEmpty && notification.conversation.isEmpty
    }

    /// `list` without the blank cards whose match has a notification of its own, and those cards, each
    /// with the key of that notification. Nothing in a card names its match, but the two are written at
    /// about the same time: the closest pair goes together, then the closest of those left, so that every
    /// match gets its own card. A match no older than a match lasts counts.
    static func folding(_ list: [PhoneNotification]) -> (shown: [PhoneNotification], cards: [Card]) {
        let sports = list.filter(isSports)
        let blank = list.filter(isBlankCard)
        guard !sports.isEmpty, !blank.isEmpty else { return (list, []) }

        let pairs = blank.flatMap { card in
            sports.filter { $0.timeMs >= card.timeMs - Int64(lifetime * 1000) }
                .map { (card: card, match: $0, gap: abs($0.timeMs - card.timeMs)) }
        }.sorted { $0.gap < $1.gap }
        var matches: [String: String] = [:]
        var taken: Set<String> = []
        for pair in pairs where matches[pair.card.key] == nil && !taken.contains(pair.match.key) {
            matches[pair.card.key] = pair.match.key
            taken.insert(pair.match.key)
        }
        // More cards than matches: the rest belong to the closest.
        for pair in pairs where matches[pair.card.key] == nil {
            matches[pair.card.key] = pair.match.key
        }

        let cards = blank.compactMap { card in
            matches[card.key].map { Card(key: card.key, matchKey: $0, competition: card.title ?? "") }
        }
        return (list.filter { matches[$0.key] == nil }, cards)
    }

    /// A blank card left out of the list.
    struct Card: Equatable, Sendable {
        let key: String
        let matchKey: String
        let competition: String
    }

    /// The match `notification` tells of; `nil` when it is no sports notification, or the match is over.
    init?(_ notification: PhoneNotification, competition: String?) {
        guard Self.isSports(notification) else { return nil }
        let title = Self.parts(notification.title ?? "")
        let body = Self.parts(notification.body)
        guard let first = title.first ?? body.first, !(title + body).contains(where: Self.tellsTheEnd) else { return nil }

        // The score may stand in the title or in the text; without one, whoever plays whom.
        var rest = title + body
        var sides: Sides?
        if let index = rest.firstIndex(where: { Self.scoreline($0) != nil }) {
            let found = Self.scoreline(rest[index])
            sides = found?.sides
            rest[index] = found?.stage ?? ""
            // "A vs B" above "A 1 - 0 B" says nothing more.
            rest.removeAll { Self.pairing($0) != nil }
        } else if let index = rest.firstIndex(where: { Self.pairing($0) != nil }) {
            sides = Self.pairing(rest[index])
            rest.remove(at: index)
        } else {
            rest.removeFirst()
        }

        key = notification.key
        packageName = notification.packageName
        self.sides = sides
        headline = first
        rest.removeAll(where: \.isEmpty)
        detail = rest.joined(separator: " · ")
        let stands = rest.firstIndex(where: Self.isStage)
        stage = stands.map { rest[$0] }
        played = stage.flatMap(Self.played)
        if let stands { rest.remove(at: stands) }
        let telling = sides.flatMap { sides in rest.firstIndex { Self.odds($0, of: sides) != nil } }
        odds = telling.flatMap { index in sides.flatMap { Self.odds(rest[index], of: $0) } }
        if let telling { rest.remove(at: telling) }
        remark = rest.joined(separator: " · ")
        self.competition = competition.flatMap { $0.isEmpty ? nil : $0 }
        updated = NotificationTimeText.date(ofUnixMs: notification.timeMs)
    }

    // MARK: - Reading the text

    /// The parts of a line, which Google sets apart with dots, each without the picture it starts with.
    private static func parts(_ text: String) -> [String] {
        text.split(whereSeparator: { $0 == "·" || $0 == "•" || $0.isNewline }).map { part in
            let words = part.drop { $0.isWhitespace || $0.unicodeScalars.contains { $0.properties.isEmojiPresentation || $0.value == 0xFE0F } }
            return words.trimmingCharacters(in: .whitespaces)
        }.filter { !$0.isEmpty }
    }

    /// "Man Utd 2 - 1 Sunderland", also behind what just happened ("Goal! …", "Half-time: …").
    private static func scoreline(_ text: String) -> (sides: Sides, stage: String?)? {
        guard let match = text.wholeMatch(of: /(.*\S)\s+\[?(\d{1,3})\]?\s*[-–—]\s*\[?(\d{1,3})\]?\s+(\S.*)/) else { return nil }
        var home = String(match.1)
        var stage: String?
        if let split = home.lastMatch(of: /[!:]\s+/) {
            stage = String(home[..<split.range.lowerBound])
            home = String(home[split.range.upperBound...])
        }
        guard named(home), named(String(match.4)) else { return nil }
        return (Sides(home: home, away: String(match.4), score: Score(home: String(match.2), away: String(match.3))), stage)
    }

    /// "Man Utd vs Sunderland".
    private static func pairing(_ text: String) -> Sides? {
        guard let match = text.wholeMatch(of: /(\S.*?)\s+(?:[Vv][Ss]?\.?)\s+(\S.*)/) else { return nil }
        let (home, away) = (String(match.1), String(match.2))
        guard named(home), named(away) else { return nil }
        return Sides(home: home, away: away, score: nil)
    }

    /// "67'", "45+2'", "Half-time".
    private static func isStage(_ part: String) -> Bool {
        minute(part) != nil || isHalfTime(part)
    }

    private static func isHalfTime(_ part: String) -> Bool {
        ["half-time", "half time", "halftime", "ht", "하프타임", "전반 종료"].contains(part.lowercased())
    }

    /// 67 of "67'", 45 of "45+2'".
    private static func minute(_ part: String) -> Int? {
        part.wholeMatch(of: /(\d{1,3})(\s*\+\s*\d{1,2})?\s*['’′]/).flatMap { Int($0.1) }
    }

    private static func played(_ stage: String) -> Double? {
        if isHalfTime(stage) { return 0.5 }
        guard let minute = minute(stage), minute <= 90 else { return nil }
        return Double(minute) / 90
    }

    /// "MUN chance of winning: 63%"; `nil` when it cannot be told which side is meant.
    private static func odds(_ part: String, of sides: Sides) -> Odds? {
        guard let match = part.wholeMatch(of: /(.+) chance of winning: (\d{1,3})\s*%/), let percent = Int(match.2), percent <= 100 else { return nil }
        let (who, teams) = (match.1.uppercased(), sides.teams)
        let isHome = who == teams.home.code || who == sides.home.uppercased()
        let isAway = who == teams.away.code || who == sides.away.uppercased()
        guard isHome != isAway else { return nil }
        return Odds(forHome: isHome, chance: Double(percent) / 100)
    }

    /// Has a letter, and is no longer than a team's name.
    private static func named(_ text: String) -> Bool {
        text.count <= 40 && text.contains(where: \.isLetter)
    }

    private static func tellsTheEnd(_ part: String) -> Bool {
        let text = part.lowercased()
        if ["ft", "final", "result", "경기 종료", "종료"].contains(text) { return true }
        return ["full-time", "full time", "final score", "final:", "recap", "highlights", "match drawn", "won by", "하이라이트"].contains { text.contains($0) }
    }
}

private extension String {
    func lastMatch(of regex: Regex<Substring>) -> Regex<Substring>.Match? {
        matches(of: regex).last
    }
}
