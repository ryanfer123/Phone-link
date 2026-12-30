import SwiftUI

/// A match as it is drawn, in Overview and in the menu bar.
struct MatchScene: Codable, Hashable {
    struct Side: Codable, Hashable {
        var name: String
        var code: String
        /// 0xRRGGBB.
        var color: UInt32
        var second: UInt32
        var pattern: KitPattern.Kind
        /// `nil` before the start.
        var score: String?
    }

    struct Odds: Codable, Hashable {
        var forHome: Bool
        /// 0–1.
        var chance: Double
        /// "chance of winning", in the app's language.
        var label: String
    }

    var home: Side
    var away: Side
    /// "67'", "Half-time".
    var stage: String?
    /// How much of the match is played, 0–1.
    var played: Double?
    var odds: Odds?
    var remark: String

    /// The side that is ahead; `nil` while level, or when the scores are no numbers.
    var leader: WritableKeyPath<MatchScene, Side>? {
        guard let home = home.score.flatMap({ Int($0) }), let away = away.score.flatMap({ Int($0) }), home != away else { return nil }
        return home > away ? \.home : \.away
    }
}

/// The two sides with the score between them, as on a match graphic. White on `MatchField`.
struct MatchScoreboard: View {
    enum Size {
        /// The width of Overview, names beside the shields.
        case wide
        /// Half of that, or the menu bar: names below the shields.
        case narrow
    }

    let match: MatchScene
    let size: Size
    /// The score rolls and the shield of whoever scores jumps. Live Activities animate by themselves.
    var animated = false

    var body: some View {
        VStack(spacing: wide ? 18 : 12) {
            HStack(alignment: .center, spacing: wide ? 12 : 6) {
                side(match.home, isHome: true)
                center
                side(match.away, isHome: false)
            }
            if !match.remark.isEmpty {
                Text(verbatim: match.remark)
                    .font(wide ? .body.weight(.medium) : .callout.weight(.medium))
                    .foregroundStyle(.white.opacity(0.88))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            if let odds = match.odds {
                OddsStrip(odds: odds, side: odds.forHome ? match.home : match.away, wide: wide)
            } else if let played = match.played {
                MatchClock(played: played, height: wide ? 5 : 4)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
    }

    private var wide: Bool { size == .wide }

    @ViewBuilder private func side(_ side: MatchScene.Side, isHome: Bool) -> some View {
        if wide {
            HStack(spacing: 14) {
                if isHome { crest(side, 66) }
                name(side, 23).multilineTextAlignment(isHome ? .leading : .trailing)
                    .frame(maxWidth: .infinity, alignment: isHome ? .leading : .trailing)
                if !isHome { crest(side, 66) }
            }
        } else {
            VStack(spacing: 7) {
                crest(side, 46)
                name(side, 14).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func name(_ side: MatchScene.Side, _ size: CGFloat) -> some View {
        // A long word ("Mönchengladbach") stays whole, inside its panel.
        let longest = side.name.split(separator: " ").map(\.count).max() ?? 0
        return Text(verbatim: side.name)
            .font(.system(size: longest > 10 ? size * 0.72 : size, weight: .bold).width(.condensed))
            .lineLimit(2)
            .minimumScaleFactor(0.75)
    }

    @ViewBuilder private func crest(_ side: MatchScene.Side, _ size: CGFloat) -> some View {
        let crest = TeamCrest(side: side, size: size)
            .shadow(color: .black.opacity(0.35), radius: size / 12, y: size / 24)
        if animated {
            crest.phaseAnimator([false, true], trigger: side.score) { view, up in
                view.scaleEffect(up ? 1.18 : 1)
            } animation: { up in
                up ? .easeOut(duration: 0.16) : .spring(duration: 0.55, bounce: 0.45)
            }
        } else {
            crest
        }
    }

    private var center: some View {
        VStack(spacing: wide ? 6 : 4) {
            if let home = match.home.score, let away = match.away.score {
                HStack(spacing: wide ? 12 : 7) {
                    goals(home, behind: match.leader == \.away)
                    RoundedRectangle(cornerRadius: 2).fill(.white.opacity(0.45))
                        .frame(width: wide ? 14 : 8, height: wide ? 5 : 3)
                        .accessibilityHidden(true)
                    goals(away, behind: match.leader == \.home)
                }
                .animation(animated ? .smooth(duration: 0.4) : nil, value: [home, away])
            } else {
                Text(verbatim: "VS")
                    .font(.system(size: wide ? 38 : 24, weight: .black).width(.condensed))
                    .foregroundStyle(.white.opacity(0.85))
                    .accessibilityLabel(Text(verbatim: "vs"))
            }
            if let stage = match.stage { StageLine(stage: stage, wide: wide) }
        }
        .fixedSize()
        // As wide as the dark middle of the field, so the sides stand clear of its edges.
        .frame(minWidth: wide ? 176 : 108)
    }

    private func goals(_ text: String, behind: Bool) -> some View {
        Text(verbatim: text)
            .font(.system(size: wide ? 78 : 46, weight: .heavy).width(.condensed))
            .monospacedDigit()
            .kerning(-1)
            .contentTransition(.numericText())
            .opacity(behind ? 0.6 : 1)
            // The digits' own line is taller than they are.
            .padding(.vertical, wide ? -12 : -6)
    }
}

/// Where the match stands, beside a red dot: it is being played.
private struct StageLine: View {
    let stage: String
    let wide: Bool

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(TeamColor.color(0xFF5C54)).frame(width: 7, height: 7)
            Text(verbatim: stage)
                .font(.system(size: wide ? 16 : 13, weight: .bold).width(.condensed))
                .monospacedDigit()
        }
        .padding(.horizontal, wide ? 10 : 8)
        .padding(.vertical, wide ? 3 : 2)
        .background(.white.opacity(0.15), in: Capsule())
    }
}

/// Ninety minutes from end to end, with the half marked and a bright head where the match is.
private struct MatchClock: View {
    let played: Double
    let height: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let head = min(max(width * played, height), width)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.18))
                Capsule()
                    .fill(LinearGradient(colors: [.white.opacity(0.35), .white], startPoint: .leading, endPoint: .trailing))
                    .frame(width: head)
                Rectangle().fill(.black.opacity(0.55)).frame(width: 2).offset(x: width / 2 - 1)
                Circle().fill(.white)
                    .frame(width: height * 2.2, height: height * 2.2)
                    .shadow(color: .white.opacity(0.8), radius: height)
                    .offset(x: min(head, width) - height * 1.6)
            }
            .frame(height: height)
        }
        .frame(height: height)
        .padding(.vertical, height * 0.6)
        .accessibilityHidden(true)
    }
}

/// The chance of the side that is favored, large and at that side's end, over a bar that fills from there.
private struct OddsStrip: View {
    let odds: MatchScene.Odds
    let side: MatchScene.Side
    let wide: Bool

    var body: some View {
        VStack(alignment: odds.forHome ? .leading : .trailing, spacing: wide ? 6 : 5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(verbatim: "\(Int((odds.chance * 100).rounded()))%")
                    .font(.system(size: wide ? 26 : 19, weight: .heavy).width(.condensed))
                    .monospacedDigit()
                Text(verbatim: odds.label)
                    .font(wide ? .callout : .caption)
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(1)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(side.name): \(Int((odds.chance * 100).rounded()))% \(odds.label)"))
            GeometryReader { proxy in
                Capsule()
                    .fill(TeamColor.bright(side.color).gradient)
                    .frame(width: max(proxy.size.width * min(max(odds.chance, 0), 1), 8))
                    .frame(maxWidth: .infinity, alignment: odds.forHome ? .leading : .trailing)
            }
            .frame(height: wide ? 7 : 5)
            .background(.white.opacity(0.2), in: Capsule())
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Shields

/// A side's shield, in the colors and pattern of its shirt. Drawn here: no club's own crest is used.
struct TeamCrest: View {
    let side: MatchScene.Side
    let size: CGFloat
    /// Its code across the middle; too small to read in the menu bar.
    var showsCode = true

    var body: some View {
        ZStack {
            Shield().fill(LinearGradient(colors: [.white, Color(white: 0.72)], startPoint: .top, endPoint: .bottom))
            ZStack {
                Rectangle().fill(TeamColor.color(side.color))
                KitPattern(kind: side.pattern).fill(TeamColor.color(side.second))
                if showsCode { band }
                LinearGradient(
                    stops: [.init(color: .white.opacity(0.3), location: 0), .init(color: .clear, location: 0.42), .init(color: .black.opacity(0.24), location: 1)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            }
            .clipShape(Shield())
            .padding(max(1, size * 0.045))
        }
        .frame(width: size, height: size * 1.16)
        // Its name stands beside it.
        .accessibilityHidden(true)
    }

    private var band: some View {
        Text(verbatim: side.code)
            .font(.system(size: size * 0.33, weight: .heavy).width(.condensed))
            .foregroundStyle(TeamColor.ink(on: side.color))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, size * 0.08)
            .frame(maxWidth: .infinity)
            .frame(height: size * 0.4)
            .background(TeamColor.color(side.color))
            .offset(y: -size * 0.08)
    }
}

private struct Shield: Shape {
    func path(in rect: CGRect) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        path.move(to: at(0, 0.07))
        path.addQuadCurve(to: at(0.5, 0), control: at(0.3, 0.09))
        path.addQuadCurve(to: at(1, 0.07), control: at(0.7, 0.09))
        path.addLine(to: at(1, 0.54))
        path.addCurve(to: at(0.5, 1), control1: at(1, 0.8), control2: at(0.7, 0.93))
        path.addCurve(to: at(0, 0.54), control1: at(0.3, 0.93), control2: at(0, 0.8))
        path.closeSubpath()
        return path
    }
}

/// What a shirt has in its second color.
struct KitPattern: Shape {
    enum Kind: String, Codable {
        case plain, stripes, halves, hoops
    }

    let kind: Kind

    func path(in rect: CGRect) -> Path {
        func part(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
            CGRect(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height, width: width * rect.width, height: height * rect.height)
        }
        var path = Path()
        switch kind {
        case .stripes:
            for index in 0..<3 { path.addRect(part(CGFloat(index * 2 + 1) / 7, 0, 1 / 7, 1)) }
        case .halves:
            path.addRect(part(0.5, 0, 0.5, 1))
        case .hoops:
            for index in 0..<3 { path.addRect(part(0, CGFloat(index * 2 + 1) / 7, 1, 1 / 7)) }
        case .plain:
            // A chevron at the foot.
            let points: [(CGFloat, CGFloat)] = [(0, 0.58), (0.5, 0.8), (1, 0.58), (1, 0.72), (0.5, 0.94), (0, 0.72)]
            path.addLines(points.map { CGPoint(x: rect.minX + $0.0 * rect.width, y: rect.minY + $0.1 * rect.height) })
            path.closeSubpath()
        }
        return path
    }
}

// MARK: - Grounds

/// A dark ground between two slanted panels in the colors of the sides, each edged in its bright color and
/// with its shield, far too large, behind it. Dark enough for white text everywhere.
struct MatchField: View {
    let match: MatchScene
    /// A goal sweeps the panel of whoever scored.
    var animated = false

    private static let ink = Color(red: 0.043, green: 0.05, blue: 0.067)

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            ZStack {
                Self.ink
                panel(match.home, isHome: true, height: height)
                panel(match.away, isHome: false, height: height)
                // What stands below the sides (the odds, the clock) has a dark base of its own.
                LinearGradient(
                    stops: [.init(color: Self.ink.opacity(0), location: 0.42), .init(color: Self.ink.opacity(0.82), location: 0.8), .init(color: Self.ink.opacity(0.9), location: 1)],
                    startPoint: .top, endPoint: .bottom
                )
                // Floodlights.
                RadialGradient(colors: [.white.opacity(0.15), .clear], center: .top, startRadius: 0, endRadius: max(height, proxy.size.width * 0.3))
            }
        }
        .accessibilityHidden(true)
    }

    private func panel(_ side: MatchScene.Side, isHome: Bool, height: CGFloat) -> some View {
        let shape = SidePanel(isHome: isHome)
        let edge = TeamColor.bright(side.color)
        return ZStack {
            shape.fill(LinearGradient(
                colors: [TeamColor.deep(side.color), TeamColor.deep(side.color, 0.045)],
                startPoint: isHome ? .topLeading : .topTrailing, endPoint: isHome ? .bottomTrailing : .bottomLeading
            ))
            Shield().fill(.white.opacity(0.05))
                .overlay { KitPattern(kind: side.pattern).fill(.white.opacity(0.05)).clipShape(Shield()) }
                .frame(width: height * 1.35, height: height * 1.56)
                .rotationEffect(.degrees(isHome ? -14 : 14))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isHome ? .leading : .trailing)
                .offset(x: isHome ? -height * 0.42 : height * 0.42, y: height * 0.12)
                .clipShape(shape)
            if animated {
                shape.fill(edge).phaseAnimator([false, true], trigger: side.score) { view, lit in
                    view.opacity(lit ? 0.7 : 0)
                } animation: { lit in
                    lit ? .easeOut(duration: 0.14) : .easeOut(duration: 0.9)
                }
            }
            shape.edge.stroke(
                LinearGradient(stops: [.init(color: edge, location: 0.4), .init(color: edge.opacity(0), location: 0.74)], startPoint: .top, endPoint: .bottom),
                lineWidth: 3
            )
        }
    }
}

/// One side of the field, cut at a slant.
private struct SidePanel: Shape {
    let isHome: Bool

    private func ends(in rect: CGRect) -> (top: CGPoint, bottom: CGPoint) {
        // The score takes a larger share of a narrow field.
        let reach: CGFloat = rect.width < 450 ? 0.345 : 0.37
        let slant = min(rect.height * 0.16, rect.width * 0.045)
        let x = rect.minX + rect.width * (isHome ? reach : 1 - reach)
        return (CGPoint(x: x + slant, y: rect.minY), CGPoint(x: x - slant, y: rect.maxY))
    }

    func path(in rect: CGRect) -> Path {
        let (top, bottom) = ends(in: rect)
        let outer = isHome ? rect.minX : rect.maxX
        var path = Path()
        path.addLines([CGPoint(x: outer, y: rect.minY), top, bottom, CGPoint(x: outer, y: rect.maxY)])
        path.closeSubpath()
        return path
    }

    var edge: Edge { Edge(panel: self) }

    struct Edge: Shape {
        let panel: SidePanel

        func path(in rect: CGRect) -> Path {
            let (top, bottom) = panel.ends(in: rect)
            var path = Path()
            path.move(to: top)
            path.addLine(to: bottom)
            return path
        }
    }
}

enum TeamColor {
    static func color(_ rgb: UInt32) -> Color {
        let (r, g, b) = parts(rgb)
        return Color(red: r, green: g, blue: b)
    }

    /// White, or near black where white would be hard to read.
    static func ink(on rgb: UInt32) -> Color {
        luminance(rgb) > 0.3 ? Color(red: 0.07, green: 0.08, blue: 0.1) : .white
    }

    /// The color as a ground for white text: no lighter than `limit` (0.1 is 7:1 with white).
    static func deep(_ rgb: UInt32, _ limit: Double = 0.1) -> Color {
        // White would only turn gray: a cool silver stands for it.
        let rgb = luminance(rgb) > 0.8 ? 0x93AEDB : rgb
        let light = luminance(rgb)
        let (r, g, b) = parts(rgb)
        guard light > limit else { return Color(red: r, green: g, blue: b) }
        let share = limit / light
        return Color(.sRGBLinear, red: linear(r) * share, green: linear(g) * share, blue: linear(b) * share)
    }

    /// The color as a mark on a dark ground: mixed with white while it is too dark (3:1).
    static func bright(_ rgb: UInt32) -> Color {
        var (r, g, b) = parts(rgb)
        while 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b) < 0.28 {
            (r, g, b) = (r + (1 - r) * 0.12, g + (1 - g) * 0.12, b + (1 - b) * 0.12)
        }
        return Color(red: r, green: g, blue: b)
    }

    private static func parts(_ rgb: UInt32) -> (Double, Double, Double) {
        (Double((rgb >> 16) & 0xFF) / 255, Double((rgb >> 8) & 0xFF) / 255, Double(rgb & 0xFF) / 255)
    }

    private static func luminance(_ rgb: UInt32) -> Double {
        let (r, g, b) = parts(rgb)
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    private static func linear(_ value: Double) -> Double {
        value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
}
