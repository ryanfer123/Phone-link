import AppKit
import PhoneLinkEngine
import PhoneLinkKit
import SwiftUI

/// The Notifications section's detail column: the selected notification in full, with its buttons
/// and its reply field.
struct NotificationDetailColumn: View {
    @Environment(NotificationsModel.self) private var model

    var body: some View {
        let notification = model.selectedNotification
        Group {
            if let notification {
                NotificationDetail(notification: notification)
                    .id(notification.key)
            } else if model.content == .list {
                ContentUnavailableView("No Notification Selected", systemImage: "bell")
            } else {
                // The content column already says why there is no list.
                Color.clear
            }
        }
        .modifier(NotificationCommands(notification: notification))
    }
}

/// One notification: its app and time, its text, the phone's buttons and links, and at the bottom the
/// reply field when the notification takes a reply.
private struct NotificationDetail: View {
    let notification: PhoneNotification
    @Environment(NotificationsModel.self) private var model
    @Environment(ScreenMirroringModel.self) private var mirroring
    /// Raised to put the insertion point in the reply field.
    @State private var replyFocusRequest = 0

    /// The card's width: longer lines read poorly in a wide window.
    private static let width: CGFloat = 620

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    content
                    if hasButtons {
                        // One row while it fits, else one button under another.
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 8) { buttons }
                            VStack(alignment: .leading, spacing: 8) { buttons }
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(20)
                // The text wraps within this width; it must not size itself to its lines, which would
                // widen the window.
                .frame(maxWidth: Self.width, alignment: .leading)
                .background(.primary.opacity(0.035), in: Self.card)
                .overlay { Self.card.strokeBorder(.primary.opacity(0.08)) }
                .padding(20)
                .frame(maxWidth: .infinity)
            }
            if let reply = notification.reply {
                replyField(placeholder: reply.name)
                    .frame(maxWidth: Self.width)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                    .padding(.top, 8)
            }
        }
        .task(id: model.replyFocusRequest) {
            guard model.replyFocusRequest == notification.key else { return }
            replyFocusRequest += 1
            model.replyFocusRequest = nil
        }
        .onChange(of: activity) { _, activity in
            if activity == .replySent {
                AccessibilityNotification.Announcement(String(localized: "Reply sent")).post()
            }
        }
    }

    /// The surface Overview's cards have.
    private static var card: some InsettableShape { RoundedRectangle(cornerRadius: 18, style: .continuous) }

    private var activity: NotificationActivity? {
        model.activity(of: notification.key)
    }

    /// The phone has yet to answer a reply or a dismissal.
    private var isPending: Bool {
        model.isPending(notification.key)
    }

    /// Kept by the model, so selecting another notification leaves it as it is.
    private var replyText: String {
        model.replyDraft(for: notification.key)
    }

    private var canSend: Bool {
        NotificationsModel.canSend(replyText) && !isPending
    }

    /// The app's icon and name over when the notification was posted.
    private var header: some View {
        HStack(spacing: 12) {
            PhoneAppIcon(packageName: notification.packageName, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(NotificationsModel.appName(of: notification))
                    .font(.headline)
                Text(Self.postedText(NotificationTimeText.date(ofUnixMs: notification.timeMs)))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if notification.pinned {
                Image(systemName: "pin.fill").foregroundStyle(.secondary).accessibilityLabel("Pinned")
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// The title and subtitle, then the body or the conversation.
    private var content: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let title = notification.title, !title.isEmpty {
                Text(title)
                    .font(.title2.bold())
                    .textSelection(.enabled)
            }
            if let subtitle = notification.subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            if notification.conversation.isEmpty {
                if !notification.body.isEmpty {
                    LinkedText(text: notification.body, copyText: NotificationsModel.copyText(of: notification))
                        .padding(.top, 4)
                }
            } else {
                NotificationConversation(lines: notification.conversation, copyText: NotificationsModel.copyText(of: notification))
                    .padding(.top, 10)
            }
        }
    }

    private var hasButtons: Bool {
        !notification.actions.isEmpty || NotificationsModel.opensInMessages(notification) || mirroring.canOpen(notification)
    }

    /// The phone's own buttons, then where the notification opens.
    @ViewBuilder
    private var buttons: some View {
        ForEach(notification.actions, id: \.position) { action in
            Button(action.name) { model.press(action, on: notification) }
        }
        .disabled(isPending)
        if NotificationsModel.opensInMessages(notification) {
            Button("Open in Messages") { model.openInMessages(notification) }
        }
        if mirroring.canOpen(notification) {
            Button("Open on Phone") { mirroring.open(notification) }
                .help("Open it in a window showing your phone")
        }
    }

    /// The reply field, the Messages composer's: Return sends, as does its button, and Shift-Return
    /// starts a new line. Under it, how the last reply is doing; its line shows only then.
    private func replyField(placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            replyComposer(placeholder: placeholder)
            replyStatus
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.leading, 12)
        }
    }

    @ViewBuilder private var replyStatus: some View {
        switch activity {
        case .sendingReply:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Sending reply…")
            }
            .accessibilityElement(children: .combine)
        case .replySent:
            Label("Reply sent", systemImage: "checkmark.circle")
        case .dismissing, nil:
            EmptyView()
        }
    }

    private func replyComposer(placeholder: String) -> some View {
        HStack(alignment: .bottom, spacing: 6) {
            MessagesComposerField(
                text: replyText,
                placeholder: placeholder,
                isEditable: true,
                onChange: { model.setReplyDraft($0, for: notification.key) },
                onSubmit: send,
                onEscape: nil,
                onPasteImages: nil,
                focusRequest: replyFocusRequest
            )
            Button(action: send) {
                Label("Send", systemImage: "arrow.up.circle.fill")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .font(.title3)
            .help("Send")
            .disabled(!canSend)
            .padding(.bottom, 2)
        }
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .padding(.vertical, 2)
        .modifier(ReplyFieldBackground())
    }

    private func send() {
        guard canSend else {
            NSSound.beep()
            return
        }

        model.sendReply(replyText, to: notification)
    }

    /// "Today at 1:32 PM", "Yesterday at 9:05 AM", else the date and the time, in the user's format.
    private static func postedText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        return formatter.string(from: date)
    }
}

/// The reply field's outline, a capsule while the reply is one line: Liquid Glass where the system
/// has it, else a stroke.
private struct ReplyFieldBackground: ViewModifier {
    private static let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)

    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.glassEffect(.regular, in: Self.shape)
        } else {
            content.background(Self.shape.strokeBorder(.separator))
        }
    }
}

/// The detail's toolbar: Pin and Dismiss at its trailing end, where Mail keeps a message's commands.
private struct NotificationCommands: ViewModifier {
    let notification: PhoneNotification?
    @Environment(NotificationsModel.self) private var model

    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            // Liquid Glass toolbars start a column's items at its leading edge, and hand the space of a
            // detail column without items to the list column, whose Clear All would then move to the
            // window's edge; the flexible spacer keeps both where they belong.
            content.toolbar {
                ToolbarSpacer(.flexible)
                if let notification {
                    ToolbarItemGroup { buttons(for: notification) }
                }
            }
        } else if let notification {
            content.toolbar {
                ToolbarItemGroup { buttons(for: notification) }
            }
        } else {
            content
        }
    }

    @ViewBuilder
    private func buttons(for notification: PhoneNotification) -> some View {
        Button {
            model.setPinned(notification, !notification.pinned)
        } label: {
            Label(notification.pinned ? "Unpin" : "Pin", systemImage: notification.pinned ? "pin.slash" : "pin")
        }
        .help(notification.pinned ? "Unpin" : "Pin")
        Button {
            model.dismiss(notification)
        } label: {
            Label("Dismiss", systemImage: "xmark")
        }
        .help(model.activity(of: notification.key) == .sendingReply ? "Your reply is still being sent" : "Dismiss")
        // It would drop a reply that has yet to reach the phone.
        .disabled(model.isPending(notification.key))
    }
}

/// A messaging-style notification as a chat: each sender's picture and name with their messages in
/// bubbles, whose web and e-mail addresses are links.
private struct NotificationConversation: View {
    let lines: [NotificationLine]
    /// What a message's Copy takes while nothing in it is selected: the whole notification.
    let copyText: String

    private static let bubble = RoundedRectangle(cornerRadius: 14, style: .continuous)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(runs.enumerated()), id: \.offset) { _, run in
                HStack(alignment: .top, spacing: 10) {
                    if let sender = run.sender {
                        Monogram(name: sender, size: 30)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        if let sender = run.sender {
                            Text(sender)
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help(sender)
                                .textSelection(.enabled)
                        }
                        ForEach(Array(run.messages.enumerated()), id: \.offset) { _, message in
                            LinkedText(text: message, copyText: copyText)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(.primary.opacity(0.07), in: Self.bubble)
                        }
                    }
                }
            }
        }
    }

    /// The lines as sender runs. A run may have no sender: the engine drops the first heading when it
    /// became the title, and a conversation with a blank sender has no headings at all.
    private var runs: [(sender: String?, messages: [String])] {
        var runs: [(sender: String?, messages: [String])] = []
        for line in lines {
            switch line {
            case let .sender(name):
                runs.append((name, []))
            case let .message(text):
                if runs.isEmpty {
                    runs.append((nil, []))
                }
                runs[runs.count - 1].messages.append(text)
            }
        }
        return runs
    }
}
