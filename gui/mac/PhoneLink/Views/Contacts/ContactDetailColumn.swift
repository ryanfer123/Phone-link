import AppKit
import PhoneLinkEngine
import PhoneLinkKit
import SwiftUI

/// The Contacts section's detail column: the selected contact's card, and the failures of the section's
/// actions.
struct ContactDetailColumn: View {
    @Environment(ContactsModel.self) private var model

    var body: some View {
        Group {
            if model.content != .list {
                // The content column already says why there is no list.
                Color.clear
            } else if let card = model.card {
                ContactCardView(card: card)
                    .id(card.contactId)
            } else if model.selection == nil {
                ContentUnavailableView("No Contact Selected", systemImage: "person.crop.circle")
            } else {
                // The card is being read.
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .alert(model.alert?.title ?? "", isPresented: alertShown, presenting: model.alert) { _ in
            Button("OK") {}
        } message: { alert in
            Text(alert.message)
        }
    }

    private var alertShown: Binding<Bool> {
        Binding(get: { model.alert != nil }, set: { if !$0 { model.alert = nil } })
    }
}

/// One contact: their picture, name and work over their numbers, addresses, links, dates and notes.
private struct ContactCardView: View {
    let card: ContactCard
    @Environment(ContactsModel.self) private var model
    @Environment(CallControlModel.self) private var calls

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                header
                    .modifier(DetailCard())
                if !groups.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(groups, id: \.self) { group in
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: group.symbol)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 30, height: 30)
                                    .background(.primary.opacity(0.06), in: Circle())
                                    .padding(.top, 11)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 0) {
                                    rows(of: group)
                                }
                            }
                            .overlay(alignment: .top) {
                                if group != groups.first {
                                    Divider().padding(.leading, 42)
                                }
                            }
                        }
                    }
                    .modifier(DetailCard(verticalPadding: 4))
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity)
        }
    }

    /// The kinds of field a card shows, in their order.
    private enum FieldGroup: CaseIterable {
        case phones, emails, addresses, links, dates, notes

        var symbol: String {
            switch self {
            case .phones: "phone"
            case .emails: "envelope"
            case .addresses: "mappin.and.ellipse"
            case .links: "link"
            case .dates: "calendar"
            case .notes: "text.alignleft"
            }
        }
    }

    /// The kinds this contact has something of.
    private var groups: [FieldGroup] {
        FieldGroup.allCases.filter { group in
            switch group {
            case .phones: !card.phoneNumbers.isEmpty
            case .emails: !card.emailAddresses.isEmpty
            case .addresses: !card.postalAddresses.isEmpty
            case .links: !card.urls.isEmpty
            case .dates: !card.dates.isEmpty
            case .notes: !card.notes.isEmpty
            }
        }
    }

    @ViewBuilder
    private func rows(of group: FieldGroup) -> some View {
        switch group {
        case .phones:
            ForEach(Array(card.phoneNumbers.enumerated()), id: \.offset) { index, number in
                ContactFieldRow(label: ContactsFormat.label(number.label, in: .phone), value: number.shown, divided: index > 0) {
                    Text(number.shown)
                        .textSelection(.enabled)
                } trailing: {
                    HStack(spacing: 8) {
                        if calls.isOffered && calls.hasCallHistory {
                            CallButton(number: number.shown, iconOnly: true)
                        }
                        Button {
                            model.message(number)
                        } label: {
                            Label("Message", systemImage: "message")
                                .labelStyle(.iconOnly)
                        }
                        .help("Send a message to \(number.shown)")
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                }
            }
        case .emails:
            fields(card.emailAddresses, .email) { value in
                ContactLink(value) { model.email(value) }
                    .help("Write an email to \(value)")
            }
        case .addresses:
            fields(card.postalAddresses, .address) { value in
                ContactLink(value) { model.showOnMap(value) }
                    .help("Show in Maps")
            }
        case .links:
            fields(card.urls, .url) { value in
                ContactLink(value) { model.open(link: value) }
                    .help("Open in your browser")
            }
        case .dates:
            fields(card.dates, .date) { value in
                Text(value)
                    .textSelection(.enabled)
            }
        case .notes:
            ContactFieldRow(label: String(localized: "notes"), value: card.notes, divided: false) {
                Text(card.notes)
                    .textSelection(.enabled)
            }
        }
    }

    /// The picture, the name, and under it the nickname and the work.
    private var header: some View {
        PersonHeader(name: ContactsModel.name(card.name), isNamed: !card.name.isEmpty) {
            ContactAvatar(contactId: card.contactId, name: card.name, hasPhoto: card.hasThumbnail, size: 72)
        } lines: {
            if !card.nickname.isEmpty && card.nickname != card.name {
                Text("“\(card.nickname)”")
            }
            if let subtitle = ContactsFormat.subtitle(card) {
                Text(subtitle)
            }
        }
    }

    /// The fields of one kind, each with its label.
    private func fields<Value: View>(
        _ fields: [ContactCardField],
        _ section: ContactFieldSection,
        @ViewBuilder value: @escaping (String) -> Value
    ) -> some View {
        ForEach(Array(fields.enumerated()), id: \.offset) { index, field in
            ContactFieldRow(label: ContactsFormat.label(field.label, in: section), value: field.value, divided: index > 0) {
                value(field.value)
            }
        }
    }
}

/// A value that opens something. The system's link button centers the lines of an address.
private struct ContactLink: View {
    let value: String
    let open: () -> Void

    init(_ value: String, open: @escaping () -> Void) {
        self.value = value
        self.open = open
    }

    var body: some View {
        Button(action: open) {
            Text(value)
                .foregroundStyle(.link)
                .multilineTextAlignment(.leading)
        }
        .buttonStyle(.plain)
        .modifier(LinkPointer())
        .accessibilityAddTraits(.isLink)
    }
}

/// The pointing hand over a link, where SwiftUI can set it (macOS 15).
private struct LinkPointer: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.pointerStyle(.link)
        } else {
            content
        }
    }
}

/// One field: its label over its value, an action at the trailing edge, and Copy in its menu; a
/// divider above it when it follows another field of its group.
private struct ContactFieldRow<Value: View, Trailing: View>: View {
    let label: String
    let value: String
    let divided: Bool
    let content: Value
    let trailing: Trailing

    init(
        label: String,
        value: String,
        divided: Bool,
        @ViewBuilder content: () -> Value,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self.label = label
        self.value = value
        self.divided = divided
        self.content = content()
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            trailing
        }
        .padding(.vertical, 9)
        .overlay(alignment: .top) {
            if divided {
                Divider()
            }
        }
        .contentShape(Rectangle())
        .contextMenu {
            Button("Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(value, forType: .string)
            }
        }
    }
}
