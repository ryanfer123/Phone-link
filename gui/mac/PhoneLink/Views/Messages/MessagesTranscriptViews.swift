import AppKit
import PhoneLinkEngine
import PhoneLinkKit
import QuickLook
import SwiftUI

/// Messages oldest first, opened at the newest. It follows the ones that arrive while it is at the
/// bottom, and always one the user sends; while the user reads older ones it stays there and offers a
/// button to the new ones (`MessagesTranscriptMove`).
struct MessagesTranscriptList: View {
    let rows: [MessagesTranscriptRow]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Messages arrived below what is shown.
    @State private var hasNewMessages = false
    @State private var place = MessagesTranscriptPlace()

    private static let end = "end"

    var body: some View {
        let starts = Self.runStarts(in: rows)
        // Only a group's messages name their senders.
        let inGroup = rows.contains { $0.sender != nil }
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 3) {
                    ForEach(rows) { row in
                        MessagesTranscriptItem(row: row, startsRun: starts.contains(row.id), inGroup: inGroup)
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .scrollView) } action: { place.rows[row.id] = $0 }
                            .onDisappear { place.rows[row.id] = nil }
                    }
                    // The space below the newest message.
                    Color.clear
                        .frame(height: 6)
                        .id(Self.end)
                        .modifier(MessagesEndReader(reachedBottom: reachedBottom))
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
            }
            .modifier(MessagesBottomAnchor())
            .modifier(MessagesBottomReader(reachedBottom: reachedBottom))
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                place.height = height
                // The composer grew a line, or the window changed: the newest message stays in view.
                if place.isAtBottom { scroll(proxy, animated: false) }
            }
            .overlay(alignment: .bottom) {
                if hasNewMessages {
                    newMessagesButton { scroll(proxy, animated: true) }
                }
            }
            .onChange(of: rows, initial: true) { old, new in
                rowsChanged(from: old, to: new, proxy: proxy)
            }
        }
    }

    /// The messages with another writer's before them, which stand a little apart from it.
    private static func runStarts(in rows: [MessagesTranscriptRow]) -> Set<MessagesMessageKey> {
        Set(zip(rows, rows.dropFirst()).lazy.filter { before, row in
            before.author != row.author || before.message.incoming != row.message.incoming
        }.map(\.1.id))
    }

    private func reachedBottom(_ isAtBottom: Bool) {
        place.isAtBottom = isAtBottom
        if isAtBottom, hasNewMessages { hasNewMessages = false }
    }

    private func rowsChanged(from old: [MessagesTranscriptRow], to new: [MessagesTranscriptRow], proxy: ScrollViewProxy) {
        switch MessagesTranscriptMove(from: old, to: new, isAtBottom: place.isAtBottom) {
        case .jump: scroll(proxy, animated: false)
        case .follow: scroll(proxy, animated: true)
        case .offer:
            if !hasNewMessages {
                AccessibilityNotification.Announcement(String(localized: "New Messages Below")).post()
            }
            hasNewMessages = true
        case nil: break
        }

        // Older messages came in above: what the user reads stays where it is.
        if !place.isAtBottom, let first = old.first?.id, first != new.first?.id, new.contains(where: { $0.id == first }),
           let (row, anchor) = place.top() {
            proxy.scrollTo(row, anchor: anchor)
        }

        for row in MessagesTranscript.newlyFailed(from: old, to: new) {
            if case let .failed(reason) = row.message.sendState {
                AccessibilityNotification.Announcement(MessagesFormat.notDelivered(reason)).post()
            }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy, animated: Bool) {
        reachedBottom(true)
        withAnimation(animated && !reduceMotion ? .default : nil) {
            proxy.scrollTo(Self.end, anchor: .bottom)
        }
    }

    private func newMessagesButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label("New Messages Below", systemImage: "arrow.down")
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        // Messages scroll under it, and none may show through its title.
        .background(.background, in: Capsule())
        .overlay(Capsule().strokeBorder(.separator))
        .padding(.bottom, 12)
    }
}

/// Where the transcript is scrolled to. Not observed: it changes with every step of a scroll, nothing is
/// drawn from it, and a transcript drawn again before the user's first scroll gesture goes back to its
/// bottom anchor.
@MainActor private final class MessagesTranscriptPlace {
    var isAtBottom = true
    /// The frames in the scroll view of the rows laid out.
    var rows: [MessagesMessageKey: CGRect] = [:]
    /// The scroll view's height.
    var height: CGFloat = 0

    /// The topmost message on screen, and the anchor that scrolls it to where it is now: the point that
    /// far down the message meets the point that far down the scroll view.
    func top() -> (MessagesMessageKey, UnitPoint)? {
        guard let (id, frame) = rows.filter({ $0.value.maxY > 0 && $0.value.minY < height }).min(by: { $0.value.minY < $1.value.minY }) else {
            return nil
        }
        let room = height - frame.height
        return (id, abs(room) < 1 ? .top : UnitPoint(x: 0.5, y: frame.minY / room))
    }
}

/// Opens a transcript at its newest message and, where the system can (macOS 15), keeps its bottom in
/// place while the user is there and its size changes: the composer growing a line, a message arriving.
private struct MessagesBottomAnchor: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content
                .defaultScrollAnchor(.bottom)
                .defaultScrollAnchor(.bottom, for: .sizeChanges)
        } else {
            content.defaultScrollAnchor(.bottom)
        }
    }
}

/// Says when the scroll view it modifies reaches its bottom (`true`) and leaves it (from macOS 15;
/// before, the transcript's end does: `MessagesEndReader`).
private struct MessagesBottomReader: ViewModifier {
    let reachedBottom: (Bool) -> Void
    /// This close to the end still counts as the bottom: about a message, as the height of the messages
    /// not laid out is estimated.
    private static let margin: CGFloat = 40

    private struct Position: Equatable {
        let top: CGFloat
        let below: CGFloat
    }

    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.onScrollGeometryChange(for: Position.self) { geometry in
                Position(
                    top: geometry.visibleRect.minY,
                    below: geometry.contentSize.height + geometry.contentInsets.bottom - geometry.visibleRect.maxY
                )
            } action: { old, new in
                if new.below <= Self.margin {
                    reachedBottom(true)
                } else if new.top < old.top {
                    // Scrolled up. A size that changed alone — a message added, the composer a line
                    // higher — leaves the user at the bottom, which follows.
                    reachedBottom(false)
                }
            }
        } else {
            content
        }
    }
}

/// Before macOS 15, says when the transcript is at its bottom by the view it modifies, the last of a
/// lazy stack, coming on screen and leaving it.
private struct MessagesEndReader: ViewModifier {
    let reachedBottom: (Bool) -> Void

    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content
        } else {
            content
                .onAppear { reachedBottom(true) }
                .onDisappear { reachedBottom(false) }
        }
    }
}

/// A message with the day and time above it when it starts a new stretch; a group event ("X joined")
/// as centered text.
private struct MessagesTranscriptItem: View {
    let row: MessagesTranscriptRow
    let startsRun: Bool
    let inGroup: Bool

    var body: some View {
        VStack(spacing: 8) {
            if let separator = row.separator {
                Text(separator)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
            }
            if row.message.groupEvent != nil {
                Text(MessagesFormat.groupEvent(row.message))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            } else {
                MessagesBubbleRow(row: row, inGroup: inGroup)
            }
        }
        .padding(.top, startsRun && row.separator == nil ? 9 : 0)
    }
}

/// A received message on the left in gray, a sent one on the right in the accent color: its
/// attachments, then its text, then how its send went — for one sent from this Mac its own state (with
/// Try Again when it failed), for one the phone holds unsent its mailbox.
private struct MessagesBubbleRow: View {
    let row: MessagesTranscriptRow
    /// The writer's picture stands beside the first message of a run, and the others line up with it.
    let inGroup: Bool
    @Environment(MessagesModel.self) private var model

    private var message: Message { row.message }
    private var outgoing: Bool { !message.incoming }

    var body: some View {
        // Formatted here, for the messages near the screen only.
        let time = model.time.fullTime(ms: message.timestampMs)
        HStack(alignment: .center, spacing: 6) {
            if outgoing {
                Spacer(minLength: 48)
            } else if inGroup {
                picture
                    .frame(width: 30)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.trailing, 2)
            }
            VStack(alignment: outgoing ? .trailing : .leading, spacing: 3) {
                if let sender = row.sender {
                    Text(sender)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 12)
                }
                ForEach(message.parts, id: \.part) { part in
                    MessagesPartView(part: part)
                        .help(time)
                }
                if !message.body.isEmpty || !message.subject.isEmpty {
                    textBubble(time: time)
                }
                sendStatus
            }
            .frame(maxWidth: 520, alignment: outgoing ? .trailing : .leading)
            if case .failed = message.sendState {
                Button {
                    Task { await model.retry(message.id) }
                } label: {
                    Label("Try Again", systemImage: "exclamationmark.circle.fill")
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .font(.title3)
                .foregroundStyle(.red)
                .help("Try Again")
                .disabled(model.retrying.contains(message.id))
            }
            if !outgoing {
                Spacer(minLength: 48)
            }
        }
        // The whole message, read without entering its group; its links, pictures and Try Again stay
        // elements of their own inside.
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: MessagesFormat.accessibilityText(row, time: time)))
    }

    @ViewBuilder
    private var picture: some View {
        if let sender = row.sender {
            if let contact = model.selectedConversation?.recipients.first(where: { MessagesFormat.name($0) == sender }) {
                MessagesContactAvatar(contact: contact, size: 30)
            } else {
                Monogram(name: sender, size: 30)
            }
        } else {
            Color.clear
        }
    }

    /// The subject over the body. The body's web and e-mail addresses are links, and its menu copies
    /// the message's text or a link's address.
    private func textBubble(time: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if !message.subject.isEmpty {
                Text(message.subject)
                    .bold()
                    .textSelection(.enabled)
            }
            if !message.body.isEmpty {
                LinkedText(
                    text: message.body,
                    color: outgoing ? .white : .labelColor,
                    linkColor: outgoing ? .white : .linkColor,
                    selectionColor: outgoing ? NSColor.white.withAlphaComponent(0.3) : nil,
                    copyText: MessagesFormat.copyText(of: message),
                    toolTip: time
                )
            }
        }
        .foregroundStyle(outgoing ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            outgoing ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary.opacity(0.07)),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
    }

    @ViewBuilder
    private var sendStatus: some View {
        switch message.sendState {
        case .sending:
            Text("Sending…")
                .font(.caption)
                .foregroundStyle(.secondary)
        case let .failed(reason):
            Text(MessagesFormat.notDelivered(reason))
                .font(.caption)
                .foregroundStyle(.red)
        case .sent:
            EmptyView()
        case nil:
            // The phone's own state of a message it has not delivered; it retries there, not here.
            if let status = MessagesFormat.phoneStatus(message) {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(message.mailbox == .failed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            }
        }
    }
}

/// One attachment of a message: an image inline (decoded off the main actor; its row until then), or a
/// row saying what it is with what can be done. One this Mac has the bytes of can be dragged out as a
/// file and has a menu (`MessagesAttachmentMenu`); a click on an image shows it in Quick Look.
private struct MessagesPartView: View {
    let part: MessagePart
    @Environment(MessagesModel.self) private var model
    @State private var preview: URL?

    var body: some View {
        switch part.state {
        case .image:
            MessagesAsyncImage(picture: .part(part.part, size: part.size), maxPixels: 640) { image in
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 240, maxHeight: 320)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .accessibilityLabel("Image")
                        .accessibilityAddTraits(.isButton)
                        .onTapGesture(perform: showPreview)
                } else {
                    MessagesAttachmentRow(part: part) { EmptyView() }
                }
            }
            .quickLookPreview($preview)
            .modifier(MessagesAttachmentFile(part: part, model: model))
        case .downloadable:
            MessagesAttachmentRow(part: part) {
                if model.downloading.contains(part.part) {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Button("Download") {
                        Task { await model.download(part.part) }
                    }
                    .controlSize(.small)
                }
            }
        case .playable, .openable:
            MessagesAttachmentRow(part: part) {
                Button("Open") { MessagesAttachmentActions.open(part, model: model) }
                    .controlSize(.small)
            }
            .modifier(MessagesAttachmentFile(part: part, model: model))
        case .unsupported:
            Text("Attachment not supported")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private func showPreview() {
        Task {
            preview = await MessagesAttachmentActions.file(of: part, model: model, failure: String(localized: "Attachment Not Opened"))
        }
    }
}

/// What an attachment with its bytes on this Mac offers as a file: its menu and a drag out of the window.
private struct MessagesAttachmentFile: ViewModifier {
    let part: MessagePart
    let model: MessagesModel

    func body(content: Content) -> some View {
        content
            .contextMenu { MessagesAttachmentMenu(part: part, model: model) }
            .onDrag { MessagesAttachmentActions.dragProvider(part, model: model) }
    }
}

/// An attachment shown as a row: its kind and size, and a control.
private struct MessagesAttachmentRow<Control: View>: View {
    let part: MessagePart
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(MessagesFormat.attachmentTitle(part))
            control
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var symbol: String {
        switch MessagesAttachmentKind(contentType: part.contentType) {
        case .image: "photo"
        case .video: "film"
        case .audio: "waveform"
        case .contact: "person.crop.rectangle"
        case .text: "doc.text"
        case .other: "doc"
        }
    }
}
