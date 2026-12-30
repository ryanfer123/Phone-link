import SwiftUI

/// Scalable vector landscape, shared by the phone display and empty album.
/// No camera roll or network images are needed.
struct Horizon: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let sky = Gradient(colors: [Color(red: 0.12, green: 0.19, blue: 0.6),
                                        Color(red: 0.44, green: 0.64, blue: 1), .mint])
            context.fill(Path(CGRect(origin: .zero, size: size)),
                         with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.8)))
            let sun = CGRect(x: w * 0.55, y: h * 0.24, width: w * 0.24, height: w * 0.24)
            context.fill(Path(ellipseIn: sun), with: .color(.white.opacity(0.94)))
            for (i, color) in [Color.cyan, .blue, .indigo].enumerated() {
                let y = (0.48 + CGFloat(i) * 0.16) * h
                let bend = h * (i == 1 ? 0.42 : -0.36)
                var path = Path()
                path.move(to: CGPoint(x: 0, y: y))
                path.addCurve(to: CGPoint(x: w, y: y - h * 0.05),
                              control1: CGPoint(x: w * 0.34, y: y + bend),
                              control2: CGPoint(x: w * 0.72, y: y - bend))
                path.addLine(to: CGPoint(x: w, y: h))
                path.addLine(to: CGPoint(x: 0, y: h))
                path.closeSubpath()
                context.fill(path, with: .linearGradient(Gradient(colors: [color, Color(red: 0.1, green: 0.14, blue: 0.44)]),
                    startPoint: CGPoint(x: 0, y: y), endPoint: CGPoint(x: w, y: h)))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The phone as it lies on the desk: its own wallpaper on the screen (the landscape when it sent
/// none) and, while it is live, the time.
struct GalaxyArtwork: View {
    let wallpaper: NSImage?
    let live: Bool

    static let size = CGSize(width: 132, height: 280)
    private static let bezel: CGFloat = 4

    var body: some View {
        let body = RoundedRectangle(cornerRadius: 23, style: .continuous)
        let screen = RoundedRectangle(cornerRadius: 19, style: .continuous)
        ZStack(alignment: .top) {
            Color.clear.overlay {
                if let wallpaper {
                    Image(nsImage: wallpaper).resizable().scaledToFill()
                } else {
                    Horizon()
                }
            }
            // Keeps the time readable on a bright wallpaper.
            LinearGradient(colors: [.black.opacity(0.42), .clear], startPoint: .top, endPoint: .center)
            if live {
                TimelineView(.everyMinute) { context in
                    VStack(spacing: 0) {
                        Text(context.date, format: .dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
                            .font(.system(size: 36, weight: .semibold, design: .rounded)).monospacedDigit()
                        Text(context.date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.45), radius: 4)
                    .lineLimit(1)
                }
                .padding(.top, 27)
            } else {
                Color.black.opacity(0.5)
            }
            Circle().fill(.black).frame(width: 7).padding(.top, 8)
        }
        .clipShape(screen)
        .padding(Self.bezel)
        .background(.black, in: body)
        .overlay {
            body.strokeBorder(LinearGradient(colors: [Color(white: 0.82), Color(white: 0.42), Color(white: 0.66)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5)
        }
        // The volume and side buttons.
        .background(alignment: .topTrailing) {
            VStack(spacing: 12) {
                Capsule().frame(width: 3, height: 42)
                Capsule().frame(width: 3, height: 26)
            }
            .foregroundStyle(Color(white: 0.5))
            .offset(x: 1.5, y: 58)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .saturation(live ? 1 : 0.2)
        .accessibilityHidden(true)
    }
}

struct AlbumArtwork: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var appeared = false

    var body: some View {
        ZStack {
            ForEach(-1...1, id: \.self) { index in
                Horizon().frame(width: 92, height: 70)
                    .hueRotation(.degrees(Double(index) * 55))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .padding(4).background(.white, in: RoundedRectangle(cornerRadius: 10))
                    .shadow(color: .black.opacity(0.12), radius: 5, y: 3)
                    .rotationEffect(.degrees(appeared || reduce ? Double(index) * 14 : 0))
                    .offset(x: appeared || reduce ? CGFloat(index) * 46 : 0, y: index == 0 ? -10 : 0)
                    .zIndex(index == 0 ? 1 : 0)
            }
        }
        .frame(width: 222, height: 118)
        .onAppear { appeared = true }
        .animation(reduce ? nil : .smooth(duration: 0.42), value: appeared)
        .accessibilityHidden(true)
    }
}
