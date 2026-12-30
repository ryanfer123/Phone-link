import PhoneLinkEngine
import Testing
@testable import PhoneLinkKit

struct OverviewActivityTests {
    private func conversation(_ id: Int64, at ms: Int64, unread: Int64 = 1, hidden: Bool = false) -> Conversation {
        Conversation(
            threadId: id,
            recipients: [MessageContact(address: "+15550100", name: "Alex", contactId: nil, photoContactId: nil)],
            isGroup: false,
            latestMs: ms,
            preview: nil,
            unread: unread,
            muted: false,
            hidden: hidden,
            canReply: true,
            attachmentsAllowed: true,
            activeSubscription: -1,
            maxTextLength: nil,
            maxRecipients: nil
        )
    }

    private func notification(_ key: String, at ms: Int64, title: String? = "Title", target: NotificationOpenTarget = .notifications) -> PhoneNotification {
        PhoneNotification(
            key: key,
            packageName: "com.example",
            appName: "Example",
            title: title,
            subtitle: nil,
            body: "Body",
            conversation: [],
            timeMs: ms,
            pinned: false,
            openTarget: target,
            launchSupported: true,
            isReadOnlyGroupMessage: false,
            reply: nil,
            actions: []
        )
    }

    @Test func newestFirstAcrossBothLists() {
        let items = OverviewActivity.items(conversations: [conversation(1, at: 2000)], notifications: [notification("a", at: 3000), notification("b", at: 1000)])
        #expect(items.map(\.source) == [
            .notification(key: "a", packageName: "com.example"), .conversation(1), .notification(key: "b", packageName: "com.example"),
        ])
    }

    @Test func readAndHiddenConversationsAreLeftOut() {
        #expect(OverviewActivity.items(conversations: [conversation(1, at: 1, unread: 0), conversation(2, at: 2, hidden: true)], notifications: []).isEmpty)
    }

    @Test func aMessageCountsOnceWhileMessagesListsIt() {
        let text = notification("sms", at: 1, target: .messaging)
        #expect(OverviewActivity.items(conversations: [], notifications: [text]).isEmpty)
        #expect(OverviewActivity.items(conversations: nil, notifications: [text]).count == 1)
    }

    @Test func aNotificationWithoutATitleShowsItsApp() {
        #expect(OverviewActivity.items(conversations: nil, notifications: [notification("a", at: 1, title: nil)])[0].title == "Example")
    }

    @Test func onlyTheNewestShow() {
        let many = (1...9).map { notification("\($0)", at: Int64($0)) }
        let items = OverviewActivity.items(conversations: nil, notifications: many, limit: 2)
        #expect(items.map(\.source) == [.notification(key: "9", packageName: "com.example"), .notification(key: "8", packageName: "com.example")])
    }
}
