import Foundation

/// How a side of a match is drawn: a short code on a shield in the colors and pattern of its shirt. Phones send names alone, so the
/// colors of well-known sides are kept here; any other side gets one that stays the same for its name.
public struct LiveTeam: Equatable, Sendable {
    /// "MUN", as scoreboards write it.
    public let code: String
    /// 0xRRGGBB.
    public let color: UInt32
    /// The other color of its shirt, always told apart from `color`.
    public let second: UInt32
    public let pattern: Pattern

    public enum Pattern: String, Sendable {
        case plain, stripes, halves, hoops
    }

    /// The two sides of a match, told apart: the away side changes its color, or its code, when both have
    /// the same.
    static func pair(home: String, away: String) -> (home: LiveTeam, away: LiveTeam) {
        let (first, second) = (look(of: home), look(of: away))
        let color = ([second.color] + (second.isKnown ? [second.other] : []) + palette).first { distance(first.color, $0) > 0.42 } ?? second.color
        var codes = (first.code, second.code)
        if codes.0 == codes.1 { codes = (longCode(home), longCode(away)) }
        return (
            LiveTeam(code: codes.0, color: first.color, second: beside(first.color, first.other), pattern: first.pattern),
            LiveTeam(code: codes.1, color: color, second: beside(color, second.isKnown && color != second.color ? second.color : second.other), pattern: second.pattern)
        )
    }

    private struct Look {
        let code: String
        let color: UInt32
        let other: UInt32
        let pattern: Pattern
        var isKnown = true
    }

    /// `other`, or white or near black where it would not show on `color`.
    private static func beside(_ color: UInt32, _ other: UInt32) -> UInt32 {
        [other, 0xF2F2F2, 0x1B1B1B].first { distance(color, $0) > 0.42 } ?? 0xF2F2F2
    }

    private static func look(of name: String) -> Look {
        let key = key(name)
        if let known = known[key] { return known }
        let hash = key.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
        let index = Int(hash % UInt32(palette.count))
        return Look(code: shortCode(name), color: palette[index], other: 0xF2F2F2, pattern: [.plain, .stripes, .halves, .hoops][Int(hash >> 8) % 4], isKnown: false)
    }

    /// The name without case, accents and the letters clubs carry ("FC", "AFC").
    private static func key(_ name: String) -> String {
        name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .filter { !["fc", "afc", "cf", "sc", "ac"].contains($0) }
            .joined(separator: " ")
    }

    /// The first letters of its first real word; two characters where three would not fit a badge.
    private static func shortCode(_ name: String) -> String {
        let words = words(name)
        guard let word = words.first(where: { $0.count > 2 }) ?? words.first else { return "?" }
        return word.prefix(isLatin(word) ? 3 : 2).uppercased()
    }

    /// From two words, for sides whose first words are the same: "RMA" and "RSO".
    private static func longCode(_ name: String) -> String {
        let words = words(name)
        guard words.count > 1, isLatin(words[0]) else { return shortCode(name) }
        return (words[0].prefix(1) + words[1].prefix(2)).uppercased()
    }

    private static func words(_ name: String) -> [Substring] {
        name.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).filter { !["FC", "AFC", "CF", "SC", "AC"].contains($0.uppercased()) }
    }

    private static func isLatin(_ word: Substring) -> Bool {
        word.unicodeScalars.allSatisfy { $0.value < 0x250 }
    }

    /// 0 for the same color, up to 1.7.
    private static func distance(_ a: UInt32, _ b: UInt32) -> Double {
        [16, 8, 0].map { shift in
            let difference = (Double((a >> shift) & 0xFF) - Double((b >> shift) & 0xFF)) / 255
            return difference * difference
        }.reduce(0, +).squareRoot()
    }

    private static let palette: [UInt32] = [0x2F6BDE, 0xD6453D, 0x1F9D62, 0xE08A1E, 0x7A4FD0, 0x138FA8, 0xC73F86, 0x55657F]

    private static let known: [String: Look] = {
        let list: [(names: [String], code: String, color: UInt32, other: UInt32)] = [
            // England
            (["arsenal"], "ARS", 0xDB0007, 0x063672),
            (["aston villa"], "AVL", 0x7A003C, 0x95BFE5),
            (["bournemouth"], "BOU", 0xC8102E, 0x1B1B1B),
            (["brentford"], "BRE", 0xD20000, 0xF2F2F2),
            (["brighton", "brighton hove albion"], "BHA", 0x0057B8, 0xF2F2F2),
            (["burnley"], "BUR", 0x6C1D45, 0x99D6EA),
            (["chelsea"], "CHE", 0x034694, 0xDBA111),
            (["crystal palace"], "CRY", 0x1B458F, 0xC4122E),
            (["everton"], "EVE", 0x003399, 0xF2F2F2),
            (["fulham"], "FUL", 0xF2F2F2, 0xCC0000),
            (["ipswich", "ipswich town"], "IPS", 0x3A64A3, 0xDE2C37),
            (["leeds", "leeds united", "leeds utd"], "LEE", 0xF2F2F2, 0x1D428A),
            (["leicester", "leicester city"], "LEI", 0x003090, 0xFDBE11),
            (["liverpool"], "LIV", 0xC8102E, 0x00B2A9),
            (["man city", "manchester city"], "MCI", 0x6CABDD, 0x1C2C5B),
            (["man utd", "man united", "manchester utd", "manchester united"], "MUN", 0xDA291C, 0xFBE122),
            (["newcastle", "newcastle united", "newcastle utd"], "NEW", 0x241F20, 0xF2F2F2),
            (["nottm forest", "nottingham forest", "nott m forest"], "NFO", 0xDD0000, 0xF2F2F2),
            (["southampton"], "SOU", 0xD71920, 0xFFC20E),
            (["sunderland"], "SUN", 0xEB172B, 0xF2F2F2),
            (["tottenham", "tottenham hotspur", "spurs"], "TOT", 0x132257, 0xF2F2F2),
            (["west ham", "west ham united", "west ham utd"], "WHU", 0x7A263A, 0x1BB1E7),
            (["wolves", "wolverhampton", "wolverhampton wanderers"], "WOL", 0xFDB913, 0x231F20),
            // Europe
            (["real madrid"], "RMA", 0xF2F2F2, 0xFEBE10),
            (["barcelona"], "BAR", 0xA50044, 0x004D98),
            (["atletico madrid", "atletico"], "ATM", 0xCB3524, 0xF2F2F2),
            (["real sociedad"], "RSO", 0x0067B1, 0xF2F2F2),
            (["sevilla"], "SEV", 0xD81920, 0xF2F2F2),
            (["bayern", "bayern munich", "bayern munchen"], "BAY", 0xDC052D, 0x0066B2),
            (["dortmund", "borussia dortmund"], "BVB", 0xFDE100, 0x1B1B1B),
            (["leverkusen", "bayer leverkusen"], "B04", 0xE32221, 0x1B1B1B),
            (["psg", "paris saint germain"], "PSG", 0x004170, 0xDA291C),
            (["juventus"], "JUV", 0x1B1B1B, 0xF2F2F2),
            (["inter", "inter milan"], "INT", 0x010E80, 0xF2F2F2),
            (["milan"], "MIL", 0xFB090B, 0x1B1B1B),
            (["napoli"], "NAP", 0x12A0D7, 0xF2F2F2),
            (["ajax"], "AJA", 0xD2122E, 0xF2F2F2),
            // Countries
            (["india", "ind"], "IND", 0x1C6FD0, 0xFF9933),
            (["australia", "aus"], "AUS", 0xFFCD00, 0x00843D),
            (["england", "eng"], "ENG", 0xCE1124, 0x1D3C78),
            (["new zealand", "nz"], "NZ", 0x1B1B1B, 0x5BC2E7),
            (["pakistan", "pak"], "PAK", 0x01692F, 0x8CC63F),
            (["south africa", "sa"], "SA", 0x007A4D, 0xFFB81C),
            (["sri lanka", "sl"], "SL", 0x0A2351, 0xFFBE29),
            (["bangladesh", "ban"], "BAN", 0x006A4E, 0xF42A41),
            (["west indies", "wi"], "WI", 0x7B0041, 0xF1B434),
            (["south korea", "korea republic", "대한민국"], "KOR", 0xCD2E3A, 0x0047A0),
            (["brazil"], "BRA", 0xFFDC02, 0x193375),
            (["argentina"], "ARG", 0x75AADB, 0xF2F2F2),
            (["france"], "FRA", 0x21304D, 0xF2F2F2),
            (["germany"], "GER", 0xF2F2F2, 0x1B1B1B),
            (["spain"], "ESP", 0xAA151B, 0xF1BF00),
            (["portugal"], "POR", 0xC8102E, 0x046A38),
        ]
        let striped: Set = ["BOU", "BRE", "BHA", "NEW", "SUN", "BAR", "ATM", "RSO", "JUV", "MIL", "ARG"]
        var looks: [String: Look] = [:]
        for side in list {
            for name in side.names { looks[name] = Look(
                code: side.code, color: side.color, other: side.other,
                pattern: striped.contains(side.code) ? .stripes : side.code == "CRY" ? .halves : .plain
            ) }
        }
        return looks
    }()
}
