import PhoneLinkKit
import SwiftUI

/// The top of Overview: the phone's name, how it is linked, its battery and networks, and the phone
/// itself, in the colors of its wallpaper.
struct PhoneHero: View {
    let name: String
    let model: String?
    let connected: Bool
    /// The phone's status; `nil` while it is not live.
    let summary: PhoneStatusSummary?
    let charging: Bool
    let appeared: Bool
    @Environment(WallpaperModel.self) private var wallpaper
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let height: CGFloat = 184

    private var live: Bool { summary != nil }

    var body: some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    Circle().fill(live ? Color.green : Color.orange).frame(width: 8, height: 8)
                    Text(live ? "Live" : connected ? "Waiting for status" : "Offline")
                        .fontWeight(.semibold)
                    if let model, model != name, !model.isEmpty {
                        Text(verbatim: model).foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1)
                Text(verbatim: name).font(.system(size: 34, weight: .bold, design: .rounded))
                    .lineLimit(2).minimumScaleFactor(0.7).truncationMode(.middle).textSelection(.enabled)
                    .padding(.top, 6)
                if let summary {
                    PhoneVitals(summary: summary, charging: charging, appeared: appeared || reduceMotion)
                        .padding(.top, 14)
                }
            }
            .padding(.vertical, 26)
            Spacer(minLength: 0)
            ViewThatFits(in: .horizontal) {
                // Taller than the panel, which cuts it: it hangs in the column without setting a height.
                Color.clear.frame(width: 196, height: Self.height).overlay(alignment: .top) {
                    GalaxyArtwork(wallpaper: wallpaper.image, live: live)
                        .shadow(color: .black.opacity(0.35), radius: 16, x: -4, y: 10)
                        .rotationEffect(.degrees(reduceMotion || appeared ? 8 : 2))
                        .offset(y: reduceMotion || appeared ? 24 : 70)
                }
                Color.clear.frame(width: 0, height: 0)
            }
        }
        .padding(.leading, 28)
        .frame(maxWidth: .infinity, minHeight: Self.height, alignment: .leading)
        .background { backdrop }
        .clipShape(shape)
        .overlay { shape.strokeBorder(.primary.opacity(0.08)) }
    }

    /// The wallpaper's colors under a veil that keeps the text side calm. Without it (none sent,
    /// turned off in Settings, or Reduce Transparency) a plain tint.
    private var backdrop: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            if wallpaper.showsBackground, let colors = wallpaper.colors {
                Color.clear.overlay {
                    Image(nsImage: colors).resizable().interpolation(.high)
                        .blur(radius: 24, opaque: true)
                        .saturation(live ? 1.3 : 0.2)
                }
                .clipped()
                LinearGradient(colors: [0.84, 0.82, 0.76, 0.64, 0.48, 0.34].map { Color(nsColor: .windowBackgroundColor).opacity($0) },
                               startPoint: .leading, endPoint: .trailing)
            } else {
                Color.blue.opacity(live ? 0.12 : 0.05)
            }
        }
        .accessibilityHidden(true)
    }

    private var shape: some InsettableShape { RoundedRectangle(cornerRadius: 20, style: .continuous) }
}

/// The battery, then the networks as far as they fit.
private struct PhoneVitals: View {
    let summary: PhoneStatusSummary
    let charging: Bool
    let appeared: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(networks: [summary.wifi, summary.cellular].compactMap(\.self))
            row(networks: [summary.wifi].compactMap(\.self))
            row(networks: [])
        }
    }

    private func row(networks: [PhoneStatusSummary.Glyph]) -> some View {
        HStack(spacing: 18) {
            if let percent = summary.batteryPercent {
                BatteryMeter(percent: Int(percent), charging: charging, filled: appeared)
            }
            ForEach(networks, id: \.symbol) { network in
                HStack(spacing: 7) {
                    Image(systemName: network.symbol, variableValue: network.variableValue)
                        .accessibilityHidden(true)
                    Text(verbatim: network.label)
                }
                .font(.body.weight(.medium))
                .accessibilityElement(children: .combine)
            }
        }
        .lineLimit(1)
        .fixedSize()
    }
}

/// A battery filled to the percentage beside it, as large as the network symbols it stands with: green
/// while it charges, red when it runs low.
private struct BatteryMeter: View {
    let percent: Int
    let charging: Bool
    let filled: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let inner = CGSize(width: 19, height: 7.5)

    private var color: Color { charging ? .green : percent <= 20 ? .red : .primary }

    var body: some View {
        let level = CGFloat(min(max(percent, 0), 100)) / 100
        HStack(spacing: 7) {
            HStack(spacing: 1) {
                RoundedRectangle(cornerRadius: 1.8, style: .continuous).fill(color)
                    .frame(width: filled ? max(2, Self.inner.width * level) : 2, height: Self.inner.height)
                    .frame(width: Self.inner.width, alignment: .leading)
                    .padding(2)
                    .overlay { RoundedRectangle(cornerRadius: 3.6, style: .continuous).strokeBorder(.primary.opacity(0.45), lineWidth: 1) }
                UnevenRoundedRectangle(bottomTrailingRadius: 1.2, topTrailingRadius: 1.2).fill(.primary.opacity(0.45))
                    .frame(width: 1.5, height: 4)
            }
            HStack(spacing: 3) {
                Text("\(percent)%").monospacedDigit().contentTransition(.numericText())
                if charging {
                    Image(systemName: "bolt.fill").imageScale(.small).foregroundStyle(.green)
                }
            }
        }
        .font(.body.weight(.medium))
        .animation(reduceMotion ? nil : .smooth(duration: 0.32), value: percent)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(charging ? "Charging" : "Battery")
        .accessibilityValue("\(percent)%")
    }
}
