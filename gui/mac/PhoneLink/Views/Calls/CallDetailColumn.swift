import PhoneLinkEngine
import PhoneLinkKit
import SwiftUI

/// The Calls section's detail column: the selected call's person, what can be done with their number,
/// and the calls with that number; and the failures of the section's actions.
struct CallDetailColumn: View {
    @Environment(CallsModel.self) private var model
    @Environment(CallControlModel.self) private var control

    var body: some View {
        Group {
            if model.content != .list {
                // The content column already says why there is no list.
                Color.clear
            } else if let call = model.selectedCall {
                CallCardView(call: call, calls: model.callsWithSelectedNumber)
                    .id(call.callId)
            } else {
                ContentUnavailableView("No Call Selected", systemImage: "phone")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .alert(model.alert?.title ?? "", isPresented: alertShown, presenting: model.alert) { _ in
            Button("OK") {}
        } message: { alert in
            Text(alert.message)
        }
        .alert(control.alert?.title ?? "", isPresented: controlAlertShown, presenting: control.alert) { _ in
            Button("OK") {}
        } message: { alert in
            Text(alert.message)
        }
    }

    private var alertShown: Binding<Bool> {
        Binding(get: { model.alert != nil }, set: { if !$0 { model.alert = nil } })
    }

    /// Call control's failures, while the call window is not where they show.
    private var controlAlertShown: Binding<Bool> {
        Binding(get: { control.alert != nil && control.primaryCall == nil }, set: { if !$0 { control.alert = nil } })
    }
}

/// One call's person: their picture, name and number over the actions, then every call with the number.
private struct CallCardView: View {
    let call: CallHistoryItem
    /// The calls with the number, newest first; the selected call alone for a private number.
    let calls: [CallHistoryItem]
    @Environment(CallsModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    actions
                }
                .modifier(DetailCard())
                VStack(alignment: .leading, spacing: 10) {
                    Text("Calls")
                        .font(.title3.bold())
                        .accessibilityAddTraits(.isHeader)
                    history
                        .modifier(DetailCard(verticalPadding: 4))
                }
            }
            .frame(maxWidth: DetailCard.width)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
    }

    /// The picture, the name, and the number under a contact's name.
    private var header: some View {
        PersonHeader(name: CallsFormat.name(call)) {
            CallAvatar(call: call, size: 64)
        } lines: {
            if call.name?.isEmpty == false && !call.number.isEmpty {
                Text(call.number)
            }
        }
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array((calls.isEmpty ? [call] : calls).enumerated()), id: \.element.callId) { index, entry in
                CallEntryRow(call: entry, time: model.format.fullTime(ms: entry.startMs), selected: entry.callId == call.callId)
                    .overlay(alignment: .top) {
                        if index > 0 {
                            // Under the text, clear of the symbols.
                            Divider().padding(.leading, 42)
                        }
                    }
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 8) {
            CallButton(number: call.number)
            Button {
                model.message(call)
            } label: {
                Label("Message", systemImage: "message")
            }
            .disabled(call.number.isEmpty)
            .help(call.number.isEmpty ? "A private number can't be messaged" : "Send a message to \(call.number)")
            if call.contactId != nil {
                Button {
                    model.showContact(call)
                } label: {
                    Label("Contact", systemImage: "person.crop.circle")
                }
                .help("Show in Contacts")
            }
        }
        .buttonStyle(CardActionStyle())
    }
}

/// One call with the number: what kind, when, and how long it lasted.
private struct CallEntryRow: View {
    let call: CallHistoryItem
    let time: String
    let selected: Bool

    var body: some View {
        let style = CallsFormat.style(call.kind)
        HStack(spacing: 12) {
            Image(systemName: style.symbol ?? "phone")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(style.missed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                .frame(width: 30, height: 30)
                .background(style.missed ? AnyShapeStyle(.red.opacity(0.12)) : AnyShapeStyle(.primary.opacity(0.06)), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(time)
                    .fontWeight(selected ? .semibold : .regular)
                if !style.label.isEmpty {
                    Text(style.label)
                        .font(.callout)
                        .foregroundStyle(style.missed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                }
            }
            Spacer(minLength: 8)
            if let duration = CallsFormat.duration(seconds: call.durationSecs) {
                Text(duration)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}
