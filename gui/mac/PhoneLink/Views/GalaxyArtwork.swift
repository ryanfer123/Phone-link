import SwiftUI

/// Scalable vector landscape, shared by the phone display and empty album.
/// No personal wallpaper, camera roll, or network images are needed.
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

struct GalaxyArtwork: View {
    let live: Bool
    let appeared: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        ZStack {
            ForEach(0..<3) { index in
                Circle().stroke(Color.blue.opacity(live ? 0.16 - Double(index) * 0.04 : 0.05), lineWidth: 1)
                    .frame(width: CGFloat(94 + index * 32))
            }
            Horizon()
                .frame(width: 45, height: 96)
                .overlay(alignment: .top) { Circle().fill(.black).frame(width: 3).padding(.top, 3) }
                .clipShape(RoundedRectangle(cornerRadius: 7))
                .padding(2.5)
                .background(Color(white: 0.09), in: RoundedRectangle(cornerRadius: 9))
                .overlay { RoundedRectangle(cornerRadius: 9).stroke(Color(white: 0.53), lineWidth: 1.2) }
                .shadow(color: .indigo.opacity(0.24), radius: 7, x: 0, y: 5)
                .rotationEffect(.degrees(reduce || !appeared ? 0 : live ? 9 : -5))
                .saturation(live ? 1 : 0.15)
                .offset(y: reduce || appeared ? 0 : 12)
        }
        .frame(width: 110, height: 102)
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
