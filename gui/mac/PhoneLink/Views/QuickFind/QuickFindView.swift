import PhoneLinkEngine
import PhoneLinkKit
import SwiftUI

/// Quick Find: one field over the phone's conversations, contacts, apps and notifications and the
/// app's commands. The field keeps the keyboard focus; the panel sends it the arrow keys, Return and
/// Escape (`QuickFindPanel`).
struct QuickFindView: View {
    static let size = CGSize(width: 620, height: 440)

    @Environment(QuickFindModel.self) private var model
    @FocusState private var fieldFocused: Bool

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Search", text: $model.query, prompt: Text("Search your phone"))
                    .textFieldStyle(.plain)
                    .font(.system(size: 21))
                    .focused($fieldFocused)
                    .autocorrectionDisabled()
            }
            .padding(.horizontal, 18)
            .frame(height: 58)
            Divider()
            results
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            hints
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(.regularMaterial)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.primary.opacity(0.12)) }
        .onAppear { fieldFocused = true }
        // The field keeps the focus, so VoiceOver is told which row the arrow keys reached.
        .onChange(of: model.selection) { _, target in
            guard let target, let item = model.sections.lazy.flatMap(\.items).first(where: { $0.target == target }) else { return }
            AccessibilityNotification.Announcement(item.title).post()
        }
        .onChange(of: model.foundNothing) { _, nothing in
            if nothing { AccessibilityNotification.Announcement(String(localized: "No results")).post() }
        }
    }

    private var shape: some InsettableShape {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
    }

    @ViewBuilder
    private var results: some View {
        if model.foundNothing {
            ContentUnavailableView.search(text: model.query)
        } else {
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(model.sections) { section in
                            Text(section.group.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 10)
                                .padding(.top, 10)
                                .padding(.bottom, 3)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(section.items) { item in
                                QuickFindRow(item: item, selected: item.target == model.selection)
                                    .id(item.target)
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                }
                .onChange(of: model.selection) { _, target in
                    if let target { scroll.scrollTo(target) }
                }
            }
        }
    }

    private var hints: some View {
        HStack(spacing: 16) {
            hint("↑↓", "Select")
            hint("↩", "Open")
            Spacer()
            hint("esc", "Close")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 18)
        .frame(height: 30)
        .accessibilityHidden(true)
    }

    private func hint(_ key: String, _ title: LocalizedStringKey) -> some View {
        HStack(spacing: 5) {
            Text(verbatim: key).fontWeight(.semibold)
            Text(title)
        }
    }
}

private struct QuickFindRow: View {
    let item: QuickFindItem
    let selected: Bool
    @Environment(QuickFindModel.self) private var model

    var body: some View {
        Button { model.activate(item.target) } label: {
            HStack(spacing: 11) {
                QuickFindIcon(item: item, selected: selected)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: item.title)
                        .lineLimit(1)
                    if !item.subtitle.isEmpty {
                        Text(verbatim: item.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(selected ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.secondary))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(selected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, 10)
            .frame(minHeight: 42)
            .background(selected ? AnyShapeStyle(Color(nsColor: .selectedContentBackgroundColor)) : AnyShapeStyle(.clear),
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onContinuousHover { phase in
            // Only a moving pointer selects: rows that scroll under a still one keep the keyboard's choice.
            if case .active = phase, NSApp.currentEvent?.type == .mouseMoved { model.select(item.target) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// A row's picture: the person, the app, or a command's symbol.
private struct QuickFindIcon: View {
    let item: QuickFindItem
    let selected: Bool
    @Environment(MessagesModel.self) private var messages

    var body: some View {
        switch item.target {
        case .action:
            Image(systemName: item.symbol ?? "command")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                // On the selection's own color the accent would disappear.
                .background(selected ? AnyShapeStyle(.white.opacity(0.22)) : AnyShapeStyle(Color.accentColor.gradient),
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .accessibilityHidden(true)
        case let .conversation(threadId):
            MessagesAvatar(recipients: messages.conversations.first { $0.threadId == threadId }?.recipients ?? [], size: 28)
        case let .contact(id, hasPhoto):
            ContactAvatar(contactId: id, name: item.title, hasPhoto: hasPhoto, size: 28)
        case let .app(packageName), let .notification(_, packageName):
            PhoneAppIcon(packageName: packageName, size: 28)
        }
    }
}
