import AppKit
import Foundation
import PhoneLinkEngine
import Testing
@testable import PhoneLinkKit

struct LiveItemTests {
    private static let start: Int64 = 1_798_656_036_000
    private static let sports = "0|com.google.android.googlequicksearchbox|g:-2101::SUMMARY::sports"
    private static let nowBar = "0|com.samsung.android.app.aodservice|g:google_sports_nowbar_group_key"

    private func note(
        _ key: String, _ title: String?, _ body: String = "", group: String? = nil, live: Bool = false, at ms: Int64 = start,
        target: NotificationOpenTarget = .notifications
    ) -> PhoneNotification {
        PhoneNotification(
            key: key, packageName: "com.example", appName: "Example", title: title, subtitle: nil, body: body, conversation: [], timeMs: ms,
            pinned: false, openTarget: target, launchSupported: true, isReadOnlyGroupMessage: false, reply: nil, actions: [],
            groupKey: group, liveStyle: live
        )
    }

    private func match(_ title: String, _ body: String = "") -> LiveMatch? {
        LiveMatch(note("m", title, body, group: Self.sports), competition: nil)
    }

    private func date(_ ms: Int64) -> Date { NotificationTimeText.date(ofUnixMs: ms) }

    /// As a Galaxy S26 sent it.
    @Test func aMatchAboutToStart() throws {
        let match = try #require(match("⏰ Man Utd vs Sunderland", "🎲 MUN chance of winning: 63%"))
        #expect(match.sides == .init(home: "Man Utd", away: "Sunderland", score: nil))
        #expect(match.detail == "MUN chance of winning: 63%")
        #expect(match.line == "Man Utd vs Sunderland")
    }

    @Test(arguments: [
        ("⚽ Man Utd 2 - 1 Sunderland", "67'", "67'"),
        ("Goal! Man Utd 2-1 Sunderland", "", "Goal"),
        ("Half-time: Man Utd 2 – 1 Sunderland", "", "Half-time"),
        ("Man Utd vs Sunderland", "Man Utd [2] - 1 Sunderland · 67'", "67'"),
    ])
    func aScore(_ title: String, _ body: String, _ detail: String) throws {
        let match = try #require(match(title, body))
        #expect(match.sides == .init(home: "Man Utd", away: "Sunderland", score: .init(home: "2", away: "1")))
        #expect(match.detail == detail)
        #expect(match.line == "Man Utd 2–1 Sunderland")
    }

    @Test func whoIsExpectedToWin() throws {
        let home = try #require(match("⏰ Man Utd vs Sunderland", "🎲 MUN chance of winning: 63%"))
        #expect(home.odds == .init(forHome: true, chance: 0.63))
        #expect(home.stage == nil && home.remark.isEmpty && home.played == nil)
        // As a Galaxy S26 sent it.
        #expect(match("⏰ Ipswich Town vs Chelsea", "🎲 CHE chance of winning: 58%")?.odds == .init(forHome: false, chance: 0.58))
        #expect(match("Man Utd vs Sunderland", "XYZ chance of winning: 63%")?.odds == nil)
        #expect(match("Man Utd vs Sunderland", "MUN chance of winning: 630%")?.odds == nil)
    }

    @Test(arguments: [
        ("67' · Goal by A. Lindqvist", "67'", "Goal by A. Lindqvist"),
        ("Half-time", "Half-time", ""),
        ("Red card · 45+2'", "45+2'", "Red card"),
    ])
    func whereAMatchStands(_ body: String, _ stage: String, _ remark: String) throws {
        let match = try #require(match("Man Utd 2 - 1 Sunderland", body))
        #expect(match.stage == stage && match.remark == remark)
    }

    @Test(arguments: [("67'", 67.0 / 90), ("45+2'", 0.5), ("Half-time", 0.5), ("90+4'", 1), ("104'", nil), ("Goal", nil)] as [(String, Double?)])
    func howMuchIsPlayed(_ body: String, _ played: Double?) throws {
        #expect(try #require(match("Man Utd 2 - 1 Sunderland", body)).played == played)
    }

    @Test(arguments: [
        ("Man Utd", "Sunderland", "MUN", "SUN"),
        ("Harbor FC", "Northgate", "HAR", "NOR"),
        ("FC Harbor", "Harbor City", "HAR", "HCI"),
        ("Real Madrid", "Real Sociedad", "RMA", "RSO"),
        ("울산", "전북 현대", "울산", "전북"),
    ])
    func teamsHaveCodesAndColorsOfTheirOwn(_ home: String, _ away: String, _ first: String, _ second: String) {
        let teams = LiveTeam.pair(home: home, away: away)
        #expect(teams.home.code == first && teams.away.code == second)
        #expect(teams.home.color != teams.away.color)
        #expect(teams.home.color != teams.home.second && teams.away.color != teams.away.second)
        // The same in every run of the app, unlike a hash value.
        #expect(LiveTeam.pair(home: home, away: away) == teams)
    }

    /// Man Utd and Sunderland both play in red.
    @Test func theAwaySideChangesItsColorWhenBothHaveTheSame() {
        let sunderland = LiveTeam.pair(home: "Man Utd", away: "Sunderland").away
        #expect(sunderland.color == 0xF2F2F2 && sunderland.second == 0xEB172B && sunderland.pattern == .stripes)
        #expect(LiveTeam.pair(home: "Chelsea", away: "Sunderland").away.color == 0xEB172B)
    }

    @Test func textInAnotherWordingStaysAsItIs() throws {
        let match = try #require(match("Match delayed by rain", "Play resumes at 20:30 at Old Trafford"))
        #expect(match.sides == nil && match.headline == "Match delayed by rain")
        #expect(match.detail == "Play resumes at 20:30 at Old Trafford")
    }

    @Test(arguments: [
        ("AUS vs NZ · Watch match recap", "Match drawn · Test 3 of 4 (NZ leads 1-0) · Day 5 · Session 3"),
        ("Man Utd 2 - 1 Sunderland", "FT"),
        ("Full-time: Man Utd 2 - 1 Sunderland", ""),
        ("", ""),
    ])
    func aMatchThatIsOver(_ title: String, _ body: String) {
        #expect(match(title, body) == nil)
    }

    /// macOS takes 4 KB for a Live Activity, and a cover full of detail still has to fit.
    @Test func aCoverFitsALiveActivity() throws {
        let context = try EdgeImageIO.context(width: 600, height: 400, space: EdgeImageIO.sRGB(), alpha: .noneSkipLast)
        var value: UInt32 = 7
        for y in stride(from: 0, to: 400, by: 8) {
            for x in stride(from: 0, to: 600, by: 8) {
                value = value &* 1_103_515_245 &+ 12_345
                context.setFillColor(red: CGFloat(value >> 8 & 0xFF) / 255, green: CGFloat(value >> 16 & 0xFF) / 255, blue: CGFloat(value >> 24) / 255, alpha: 1)
                context.fill(CGRect(x: x, y: y, width: 8, height: 8))
            }
        }
        let art = try EdgeImageIO.encode(EdgeImageIO.makeImage(context), as: .png)
        let cover = try #require(MediaControlsModel.Session.cover(art))
        #expect(cover.count <= MediaControlsModel.Session.coverLimit)
        let image = try EdgeImageIO.decode(cover)
        #expect(image.width == image.height && image.width >= 48)
        #expect(MediaControlsModel.Session.cover(Data("no picture".utf8)) == nil)
    }

    @Test func aHeadlineWithVsIsNoMatch() {
        let news = note("n", "India vs Pakistan", "What to know", group: "0|com.google|g:1::SUMMARY::ct")
        #expect(LiveItems.posted(in: [news], cards: [], now: date(Self.start)).isEmpty)
    }

    @Test func theBlankCardIsFoldedIntoItsMatch() throws {
        let google = note("google", "⏰ Man Utd vs Sunderland", "MUN 63%", group: Self.sports)
        let old = note("old", "AUS vs NZ", "Day 1", group: Self.sports, at: Self.start - 12 * 3_600_000)
        let card = note("samsung", "Premier League", group: Self.nowBar, live: true, at: Self.start + 240)

        let folded = LiveMatch.folding([card, google, old])
        #expect(folded.shown.map(\.key) == ["google", "old"])
        #expect(folded.cards == [.init(key: "samsung", matchKey: "google", competition: "Premier League")])

        let items = LiveItems.posted(in: folded.shown, cards: folded.cards, now: date(Self.start + 60_000))
        guard case let .match(match)? = items.first, items.count == 1 else { Issue.record("\(items)"); return }
        #expect(match.competition == "Premier League")
    }

    /// The times a Galaxy S26 sent: Samsung wrote the first match's card again long after its notification.
    @Test func twoMatchesKeepTheirOwnCards() {
        let united = note("united", "⏰ Man Utd vs Sunderland", group: Self.sports, at: 1_798_658_433_833)
        let ipswich = note("ipswich", "⏰ Ipswich Town vs Chelsea", group: Self.sports, at: 1_798_658_770_959)
        let first = note("first", "Premier League", group: Self.nowBar, live: true, at: 1_798_659_344_173)
        let second = note("second", "Premier League", group: Self.nowBar, live: true, at: 1_798_658_771_057)

        let folded = LiveMatch.folding([first, second, ipswich, united])
        #expect(folded.shown.map(\.key) == ["ipswich", "united"])
        #expect(folded.cards.first { $0.key == "first" }?.matchKey == "united")
        #expect(folded.cards.first { $0.key == "second" }?.matchKey == "ipswich")
        // A card without a match left over still stays out of the list.
        #expect(LiveMatch.folding([first, second, ipswich]).shown.map(\.key) == ["ipswich"])
    }

    @Test func aBlankCardStaysWithoutItsMatch() {
        let card = note("samsung", "Premier League", group: Self.nowBar, live: true)
        let old = note("old", "AUS vs NZ", "Day 1", group: Self.sports, at: Self.start - 12 * 3_600_000)
        #expect(LiveMatch.folding([card]).shown.count == 1)
        #expect(LiveMatch.folding([card, old]).shown.count == 2)
        // One that says something is no blank card.
        let telling = note("samsung", "Premier League", "Man Utd 1 - 0 Sunderland", group: Self.nowBar, live: true)
        #expect(LiveMatch.folding([telling, note("g", "A vs B", group: Self.sports)]).shown.count == 2)
    }

    @Test func aMatchWithoutNewsEnds() throws {
        let list = [note("m", "A vs B", group: Self.sports)]
        let items = LiveItems.posted(in: list, cards: [], now: date(Self.start + 60_000))
        #expect(items.count == 1)
        let expiry = try #require(LiveItems.expiry(of: items))
        #expect(LiveItems.posted(in: list, cards: [], now: expiry).isEmpty)
    }

    @Test func otherLiveNotificationsShowOnlyWithText() {
        let ride = note("ride", "Your driver is near", "3 min away", live: true)
        let list = [ride, note("empty", "Timer", live: true), note("plain", "Mail", "Hello"), note("call", "Call", "Ongoing", live: true, target: .calls)]
        #expect(LiveItems.posted(in: list, cards: [], now: date(Self.start)).map(\.id) == ["ride"])
    }

    @Test func transfersTellHowFarTheyAre() {
        let items = LiveItems.transfers(FileTransfers(
            send: FileSendProgress(phase: .sending, fileNames: ["a.jpg"], bytesDone: 25, bytesTotal: 100),
            receive: FileReceiveProgress(starting: true, fileNames: [], bytesDone: 0, bytesTotal: 0)
        ))
        #expect(items == [
            .transfer(.init(sending: true, title: "a.jpg", detail: "Sending to your phone", fraction: 0.25)),
            .transfer(.init(sending: false, title: "Receiving from your phone", detail: "", fraction: nil)),
        ])
    }
}
