import PhoneLinkEngine
import PhoneLinkKit
import SwiftUI

/// Overview's recent activity: the newest unread conversations, the missed calls and notifications,
/// each opening where it belongs.
struct RecentActivity: View {
    let items: [OverviewActivityItem]
    /// Why `items` is empty, when it is.
    let emptiness: OverviewActivity.Emptiness
    let open: (OverviewActivityItem.Source) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Recent").font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
            if items.isEmpty {
                Label(emptyText, systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            } else {
                VStack(spacing: 0) {
                    ForEach(items) { item in
                        if item.id != items.first?.id {
                            Divider().padding(.leading, 56)
                        }
                        ActivityRow(item: item) { open(item.source) }
                    }
                }
                .background(.primary.opacity(0.035), in: shape)
                .clipShape(shape)
                .overlay { shape.strokeBorder(.primary.opacity(0.08)) }
            }
        }
    }

    private var emptyText: LocalizedStringKey {
        switch emptiness {
        case .caughtUp: "You're all caught up."
        case .noUnreadMessages: "No unread messages"
        case .noNotifications: "No notifications"
        }
    }

    private var shape: some InsettableShape {
        RoundedRectangle(cornerRadius: 15, style: .continuous)
    }
}

private struct ActivityRow: View {
    let item: OverviewActivityItem
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ActivityIcon(source: item.source)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: item.title)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                    if !item.detail.isEmpty {
                        Text(verbatim: item.detail)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                if item.unread > 0 {
                    Text(item.unread, format: .number)
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .frame(minWidth: 18, minHeight: 18)
                        .background(Color.accentColor, in: Capsule())
                        .accessibilityLabel("\(item.unread) unread messages")
                }
                Text(NotificationTimeText.short(item.date))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 52)
            .background(.primary.opacity(hover ? 0.05 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// The person who wrote, a missed call, or the app that posted.
private struct ActivityIcon: View {
    let source: OverviewActivityItem.Source
    @Environment(MessagesModel.self) private var messages

    var body: some View {
        switch source {
        case let .conversation(threadId):
            MessagesAvatar(recipients: messages.conversations.first { $0.threadId == threadId }?.recipients ?? [], size: 32)
        case .missedCalls:
            Image(systemName: "phone.arrow.down.left")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.red)
                .frame(width: 32, height: 32)
                .background(.red.opacity(0.12), in: Circle())
                .accessibilityHidden(true)
        case let .notification(_, packageName):
            PhoneAppIcon(packageName: packageName, size: 32)
        }
    }
}
