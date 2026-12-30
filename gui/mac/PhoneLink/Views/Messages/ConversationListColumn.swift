import PhoneLinkEngine
import PhoneLinkKit
import SwiftUI

/// The Messages section's content column: the new message being written, what was sent to new
/// recipients that no conversation holds yet, the conversations newest first, and the hidden ones in a
/// section of their own — or the state that stands in for them: messages off on this Mac, not allowed
/// on the phone, the first sync, or none at all.
struct ConversationListColumn: View {
    @Environment(MessagesModel.self) private var model
    @Environment(EngineController.self) private var controller
    @Environment(\.undoManager) private var undoManager
    @State private var showsHidden = false
    @State private var confirmsDiscard = false

    var body: some View {
        @Bindable var model = model
        content
            .navigationTitle("Messages")
            // The search matches names, addresses and the latest message's preview, not every message.
            .searchable(text: $model.searchText, prompt: "Search")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        model.startNewMessage()
                    } label: {
                        Label("New Message", systemImage: "square.and.pencil")
                    }
                    .help("New Message")
                    .disabled(model.isGated)
                }
            }
            .confirmationDialog("Delete This Message?", isPresented: $confirmsDiscard) {
                Button("Delete", role: .destructive) { model.discardNewMessage() }
            } message: {
                Text("The message you're writing and its recipients will be deleted.")
            }
            // Outermost: under `searchable` and `toolbar` the split view left the column at its minimum.
            .navigationSplitViewColumnWidth(min: 260, ideal: 300, max: 420)
    }

    @ViewBuilder
    private var content: some View {
        switch model.listStatus {
        case .turnedOff:
            ContentUnavailableView {
                Label("Messages Are Off on This Mac", systemImage: "message")
            } description: {
                Text("Turn on messages to read and send your phone's texts on this Mac.")
            } actions: {
                Button("Turn On") { model.turnOnMessages() }
                    .buttonStyle(.borderedProminent)
            }
        case .permissionNeeded:
            ContentUnavailableView {
                Label("Allow Messages on Your Phone", systemImage: "message")
            } description: {
                Text("Messages from \(controller.phone?.name ?? String(localized: "your phone")) appear here after you allow access on the phone.")
            } actions: {
                Button("Send Request to Phone") {
                    Task { await model.requestPermission() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.isRequestingPermission)
            }
        case .syncing:
            ProgressView("Syncing messages…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .empty:
            ContentUnavailableView("No Messages", systemImage: "message", description: Text("Text messages from your phone appear here."))
        case .conversations:
            conversationList
        }
    }

    private var conversationList: some View {
        @Bindable var model = model
        let unsent = model.listedUnsent
        let conversations = model.visibleConversations
        let hidden = model.hiddenConversations
        let searching = !model.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return List(selection: $model.listSelection) {
            if model.showsNewMessageRow {
                MessagesNewMessageRow(preview: model.newMessagePreview)
                    .tag(MessagesListItem.newMessage)
                    .listRowSeparator(.hidden)
                    .contextMenu {
                        Button(role: .destructive) {
                            if model.newMessageHasContent {
                                confirmsDiscard = true
                            } else {
                                model.discardNewMessage()
                            }
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
            }
            ForEach(unsent) { group in
                MessagesUnsentRow(
                    unsent: group,
                    time: group.latest.map { model.time.listTime(ms: $0.timestampMs) } ?? ""
                )
                .tag(MessagesListItem.unsent(group.id))
                .listRowSeparator(.hidden)
            }
            ForEach(conversations, id: \.threadId) { conversation in
                row(conversation)
            }
            if !hidden.isEmpty {
                // Expanded while the search lists hidden conversations too.
                Section("Hidden", isExpanded: Binding(get: { showsHidden || searching }, set: { showsHidden = $0 })) {
                    ForEach(hidden, id: \.threadId) { conversation in
                        row(conversation)
                    }
                }
            }
        }
        .overlay {
            if searching && unsent.isEmpty && conversations.isEmpty && hidden.isEmpty && !model.showsNewMessageRow {
                ContentUnavailableView {
                    Label("No Results for “\(model.searchText)”", systemImage: "magnifyingglass")
                } description: {
                    Text("Only names, numbers and the latest message of each conversation are searched.")
                }
            }
        }
    }

    private func row(_ conversation: Conversation) -> some View {
        MessagesConversationRow(
            conversation: conversation,
            time: model.time.listTime(ms: conversation.latestMs),
            isSelected: model.selection == conversation.threadId,
            // The shown conversation's draft is in its composer.
            draft: model.selection == conversation.threadId ? nil : model.draftText(for: conversation.threadId),
            failure: model.deliveryFailure(in: conversation)
        )
        .tag(MessagesListItem.conversation(conversation.threadId))
        // The space between the rows keeps them apart.
        .listRowSeparator(.hidden)
        .contextMenu { contextMenu(for: conversation) }
    }

    @ViewBuilder
    private func contextMenu(for conversation: Conversation) -> some View {
        if conversation.muted {
            Button {
                model.setMuted(false, threadId: conversation.threadId)
            } label: {
                Label("Show Alerts", systemImage: "bell")
            }
        } else {
            Button {
                model.setMuted(true, threadId: conversation.threadId)
            } label: {
                Label("Hide Alerts", systemImage: "bell.slash")
            }
        }
        Divider()
        if conversation.hidden {
            Button {
                model.setHidden(false, threadId: conversation.threadId, undoManager: undoManager)
            } label: {
                Label("Show Conversation", systemImage: "eye")
            }
        } else {
            Button {
                model.setHidden(true, threadId: conversation.threadId, undoManager: undoManager)
            } label: {
                Label("Hide Conversation", systemImage: "eye.slash")
            }
        }
    }
}

/// One conversation of the list: who, the latest message or the unfinished one and when, and the mark of
/// a message not delivered, else of unread ones, and of muted alerts.
private struct MessagesConversationRow: View {
    let conversation: Conversation
    let time: String
    /// A selected row may be drawn on the accent color. Its marks take the text's color, which turns
    /// white there; the environment's `backgroundProminence` does not say so on every macOS.
    let isSelected: Bool
    let draft: String?
    let failure: SendFailure?

    var body: some View {
        HStack(spacing: 8) {
            mark
                .frame(width: 8, height: 8)
            MessagesAvatar(conversation: conversation, size: 40)
            MessagesRowText(
                title: MessagesFormat.title(conversation),
                time: time,
                preview: draft.map(MessagesFormat.draftPreview) ?? MessagesFormat.preview(conversation),
                muted: conversation.muted,
                unread: conversation.unread > 0
            )
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityValue(conversation.unread > 0 ? Text("Unread") : Text(verbatim: ""))
    }

    @ViewBuilder
    private var mark: some View {
        if let failure {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 13))
                .foregroundStyle(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.red))
                // Wider than the dot's place, which keeps the avatars in line.
                .fixedSize()
                .accessibilityLabel(MessagesFormat.notDelivered(failure))
                .help(MessagesFormat.notDelivered(failure))
        } else {
            Circle()
                .fill(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.tint))
                .opacity(conversation.unread > 0 ? 1 : 0)
        }
    }
}

/// What was sent to new recipients: to whom, and how the newest one's send went.
private struct MessagesUnsentRow: View {
    let unsent: MessagesUnsentConversation
    let time: String

    var body: some View {
        HStack(spacing: 8) {
            // The unread dot's place, so the avatars line up.
            Color.clear.frame(width: 8, height: 8)
            MessagesAvatar(recipients: unsent.recipients, size: 40)
            MessagesRowText(title: MessagesFormat.title(unsent), time: time, preview: MessagesFormat.preview(unsent), muted: false)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

/// The new message being written.
private struct MessagesNewMessageRow: View {
    let preview: String

    var body: some View {
        HStack(spacing: 8) {
            Color.clear.frame(width: 8, height: 8)
            Image(systemName: "square.and.pencil")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 40, height: 40)
                .background(.primary.opacity(0.07), in: Circle())
                .accessibilityHidden(true)
            MessagesRowText(title: String(localized: "New Message"), time: "", preview: preview, muted: false)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

/// A row's title with its time and muted mark, and the line under it.
private struct MessagesRowText: View {
    let title: String
    let time: String
    let preview: String
    let muted: Bool
    var unread = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if muted {
                    Image(systemName: "bell.slash.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Alerts Hidden")
                }
                Text(time)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
            Text(preview)
                .font(.callout)
                .foregroundStyle(unread ? .primary : .secondary)
                .lineLimit(2)
        }
    }
}
