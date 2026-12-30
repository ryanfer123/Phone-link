import SwiftUI

/// The surface of the app's cards: Overview's, and the ones the sections show their details on.
struct CardSurface: ViewModifier {
    /// Something that can be dropped here is over it.
    var isTargeted = false

    static let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)

    func body(content: Content) -> some View {
        content
            .background(isTargeted ? AnyShapeStyle(.tint.opacity(0.12)) : AnyShapeStyle(.primary.opacity(0.035)), in: Self.shape)
            .overlay {
                Self.shape.strokeBorder(isTargeted ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.08)))
            }
    }
}

/// A card of a detail column, at most as wide as a line reads well.
struct DetailCard: ViewModifier {
    static let width: CGFloat = 620
    var verticalPadding: CGFloat = 20

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 20)
            .padding(.vertical, verticalPadding)
            // The text wraps within this width; it must not size itself to its lines, which would widen
            // the window.
            .frame(maxWidth: Self.width, alignment: .leading)
            .modifier(CardSurface())
    }
}

/// A person at the top of their card: their picture beside their name and the lines under it.
struct PersonHeader<Picture: View, Lines: View>: View {
    let name: String
    var isNamed = true
    @ViewBuilder let picture: Picture
    @ViewBuilder let lines: Lines

    var body: some View {
        HStack(spacing: 16) {
            picture
            VStack(alignment: .leading, spacing: 3) {
                Text(name)
                    .font(.title2.bold())
                    .foregroundStyle(isNamed ? .primary : .secondary)
                    .accessibilityAddTraits(.isHeader)
                lines
                    .foregroundStyle(.secondary)
            }
            .textSelection(.enabled)
            Spacer(minLength: 0)
        }
    }
}

/// The main actions of a card, side by side and equally wide: a symbol over its name.
struct CardActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        CardAction(configuration: configuration)
    }

    private struct CardAction: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovered = false

        private static let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        var body: some View {
            configuration.label
                .labelStyle(StackedLabelStyle())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(.primary.opacity(configuration.isPressed ? 0.14 : hovered && isEnabled ? 0.10 : 0.06), in: Self.shape)
                .contentShape(Self.shape)
                .opacity(isEnabled ? 1 : 0.45)
                .onHover { hovered = $0 }
        }
    }

    private struct StackedLabelStyle: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            VStack(spacing: 5) {
                configuration.icon
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.tint)
                    .frame(height: 20)
                configuration.title
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
            }
        }
    }
}

/// The outline of a field that messages are written in, a capsule while it holds one line: Liquid Glass
/// where the system has it, else a stroke.
struct ComposerFieldBackground: ViewModifier {
    private static let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)

    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.glassEffect(.regular, in: Self.shape)
        } else {
            content.background(Self.shape.strokeBorder(.separator))
        }
    }
}
