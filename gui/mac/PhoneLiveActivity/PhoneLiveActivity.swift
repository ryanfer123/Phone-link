import ActivityKit
import SwiftUI
import WidgetKit

/// Draws what is live on the phone in the menu bar: a match, a transfer, what plays, the charge.
@main
struct PhoneLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        PhoneLiveActivity()
    }
}

struct PhoneLiveActivity: Widget {
    /// Opens Overview (`AppDelegate.application(_:open:)`).
    private static let overview = URL(string: "phonelink-live:overview")

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PhoneLiveAttributes.self) { context in
            LiveBanner(state: context.state)
                .padding(16)
                .background { LiveField(state: context.state) }
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(.white)
                .widgetURL(Self.overview)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    LiveBanner(state: state)
                        .padding(14)
                        .background { LiveField(state: state).clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous)) }
                }
            } compactLeading: {
                ShortForm(state: state, end: .leading).accessibilityLabel(state.spoken)
            } compactTrailing: {
                ShortForm(state: state, end: .trailing).accessibilityHidden(true)
            } minimal: {
                Minimal(state: state).accessibilityLabel(state.spoken)
            }
            .widgetURL(Self.overview)
        }
    }
}

/// One end of the short form in the menu bar: each side's shield with its goals, or what it is and how far.
private struct ShortForm: View {
    enum End {
        case leading, trailing
    }

    let state: PhoneLiveAttributes.ContentState
    let end: End

    var body: some View {
        if let match = state.match {
            let side = end == .leading ? match.home : match.away
            let behind = match.leader.map { match[keyPath: $0] != side } ?? false
            HStack(spacing: 5) {
                if end == .leading { crest(side) }
                // Before the start its code stands where the goals will.
                Text(verbatim: side.score ?? side.code)
                    .font(.system(size: side.score == nil ? 12 : 15, weight: .heavy).width(.condensed))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .opacity(behind ? 0.65 : 1)
                if end == .trailing { crest(side) }
            }
        } else if end == .leading {
            if let cover = state.coverImage {
                cover.resizable().scaledToFill().frame(width: 20, height: 20).clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            } else {
                Image(systemName: state.symbol).fontWeight(.semibold).foregroundStyle(state.tint.color)
            }
        } else if let progress = state.progress {
            HStack(spacing: 5) {
                Text(state.value).font(.system(size: 13, weight: .bold).width(.condensed)).monospacedDigit()
                ProgressRing(progress: progress, color: state.tint.color, width: 3).frame(width: 14, height: 14)
            }
        } else if state.tint == .pink {
            Image(systemName: state.symbol == "music.note" ? "waveform" : state.symbol).fontWeight(.semibold).foregroundStyle(state.tint.color)
        } else {
            Text(state.value).fontWeight(.semibold).lineLimit(1)
        }
    }

    private func crest(_ side: MatchScene.Side) -> some View {
        TeamCrest(side: side, size: 17, showsCode: false)
    }
}

private struct ProgressRing: View {
    let progress: Double
    let color: Color
    let width: CGFloat

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.3), lineWidth: width)
            Circle().trim(from: 0, to: progress)
                .stroke(color, style: .init(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(width / 2)
    }
}

/// The shortest form: the score, the cover, or a ring that fills around the symbol.
private struct Minimal: View {
    let state: PhoneLiveAttributes.ContentState

    var body: some View {
        if let match = state.match {
            if let home = match.home.score, let away = match.away.score {
                Text(verbatim: "\(home)–\(away)")
                    .font(.system(size: 13, weight: .heavy).width(.condensed))
                    .monospacedDigit()
                    .minimumScaleFactor(0.7)
            } else {
                TeamCrest(side: match.home, size: 17, showsCode: false)
            }
        } else if let progress = state.progress {
            Image(systemName: state.symbol)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(state.tint.color)
                .frame(width: 21, height: 21)
                .background { ProgressRing(progress: progress, color: state.tint.color, width: 2.5) }
        } else if let cover = state.coverImage {
            cover.resizable().scaledToFill().frame(width: 20, height: 20).clipShape(Circle())
        } else {
            Image(systemName: state.symbol).fontWeight(.semibold).foregroundStyle(state.tint.color)
        }
    }
}

/// The whole of it, below the menu bar. White on `LiveField`.
private struct LiveBanner: View {
    let state: PhoneLiveAttributes.ContentState

    var body: some View {
        Group {
            if let match = state.match {
                VStack(spacing: 10) {
                    Text(state.title)
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    MatchScoreboard(match: match, size: .narrow)
                }
            } else {
                HStack(spacing: 14) {
                    picture
                    VStack(alignment: .leading, spacing: 3) {
                        Text(state.title).font(.system(size: 16, weight: .bold)).lineLimit(1).truncationMode(.middle)
                        if !state.detail.isEmpty {
                            Text(state.detail).font(.callout).foregroundStyle(.white.opacity(0.88)).lineLimit(2)
                        }
                    }
                    Spacer(minLength: 8)
                    if !state.value.isEmpty {
                        Text(state.value)
                            .font(.system(size: 40, weight: .heavy).width(.condensed))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .fixedSize()
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var picture: some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        Group {
            if let cover = state.coverImage {
                cover.resizable().scaledToFill()
            } else {
                Image(systemName: state.symbol)
                    .font(.system(size: 23, weight: .bold))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(LinearGradient(colors: [.white.opacity(0.32), .white.opacity(0.14)], startPoint: .top, endPoint: .bottom))
            }
        }
        .frame(width: 52, height: 52)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.white.opacity(0.28)) }
        .shadow(color: .black.opacity(0.3), radius: 5, y: 2)
        .accessibilityHidden(true)
    }
}

/// What it stands on: the match's field, the cover out of focus, or a ground of its own color, which fills
/// from the leading edge with what is done.
private struct LiveField: View {
    let state: PhoneLiveAttributes.ContentState

    var body: some View {
        if let match = state.match {
            MatchField(match: match)
        } else if let cover = state.coverImage {
            GeometryReader { proxy in
                cover.resizable().scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .scaleEffect(1.3)
                    .blur(radius: 22)
                    .saturation(1.8)
                    // Dark enough for white text on a white cover.
                    .overlay(.black.opacity(0.54))
                    .clipped()
            }
        } else {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    ground(state.progress == nil ? 0.1 : 0.035)
                    if let progress = state.progress {
                        let width = proxy.size.width * min(max(progress, 0), 1)
                        ground(0.1).frame(width: proxy.size.width)
                            .mask(alignment: .leading) {
                                // Its end is soft: it may lie behind the title.
                                HStack(spacing: 0) {
                                    Rectangle()
                                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 28)
                                }
                                .frame(width: width + 14)
                            }
                        Capsule().fill(LinearGradient(colors: [.white.opacity(0.5), .white], startPoint: .leading, endPoint: .trailing))
                            .frame(width: width, height: 4)
                            .shadow(color: .white.opacity(0.6), radius: 4)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .overlay(alignment: .trailing) {
                    Image(systemName: state.symbol)
                        .font(.system(size: proxy.size.height * 1.5, weight: .black))
                        .foregroundStyle(.white.opacity(0.055))
                        .rotationEffect(.degrees(-12))
                        .fixedSize()
                        .offset(x: proxy.size.height * 0.3, y: proxy.size.height * 0.1)
                }
                .clipped()
            }
        }
    }

    private func ground(_ light: Double) -> some View {
        LinearGradient(
            colors: [TeamColor.deep(state.tint.ground.from, light), TeamColor.deep(state.tint.ground.to, light)],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
    }
}

private extension PhoneLiveAttributes.ContentState {
    var coverImage: Image? {
        cover.flatMap { NSImage(data: $0) }.map { Image(nsImage: $0) }
    }
}

private extension PhoneLiveAttributes.Tint {
    var color: Color {
        switch self {
        case .green: .green
        case .blue: .blue
        case .pink: .pink
        case .orange: .orange
        }
    }

    /// Both ends of its ground, as 0xRRGGBB.
    var ground: (from: UInt32, to: UInt32) {
        switch self {
        case .green: (0x1FB866, 0x0A5C5A)
        case .blue: (0x2F80F5, 0x3A32A8)
        case .pink: (0xF0457F, 0x5B2A9E)
        case .orange: (0xF08A24, 0xA32A2A)
        }
    }
}
