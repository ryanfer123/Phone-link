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

    private func call(_ id: Int64, _ name: String?, _ kind: CallKind = .missed, at ms: Int64) -> CallHistoryItem {
        CallHistoryItem(callId: id, number: "+15550101", name: name, contactId: nil, photoContactId: nil, kind: kind, startMs: ms, durationSecs: 0, isRead: false, phoneAccountId: "")
    }

    @Test func missedCallsAreOneRowAndTheirNotificationsAreLeftOut() throws {
        let posted = [notification("call", at: 5000, target: .calls), notification("mail", at: 1000)]
        let calls = [call(3, "Newer", .incoming, at: 6000), call(2, "Sam Rivera", at: 5000), call(1, "Dad", at: 2000)]

        let one = OverviewActivity.items(conversations: [], missedCalls: .init(unseen: 1, calls: calls), notifications: posted)
        #expect(one.map(\.source) == [.missedCalls, .notification(key: "mail", packageName: "com.example")])
        #expect(one[0].detail == "Sam Rivera")

        let two = OverviewActivity.items(conversations: [], missedCalls: .init(unseen: 2, calls: calls), notifications: posted)
        #expect(two.count == 2)
        #expect(two[0].title == "2 missed calls" && two[0].detail == "Latest from Sam Rivera")
    }

    @Test func withoutAMissedCallsRowTheNotificationStays() {
        let posted = [notification("call", at: 5000, target: .calls)]
        let seen = OverviewActivity.MissedCalls(unseen: 0, calls: [call(1, "Dad", at: 1)])
        let unknown = OverviewActivity.MissedCalls(unseen: 1, calls: [])
        #expect(seen == nil && unknown == nil)
        #expect(OverviewActivity.items(conversations: [], missedCalls: seen, notifications: posted).count == 1)
    }

    @Test func missedCallsShowWithoutMessagesAndNotifications() {
        let missed = OverviewActivity.MissedCalls(unseen: 1, calls: [call(1, "Dad", at: 1)])
        #expect(OverviewActivity.shown(conversations: nil, missedCalls: missed, notifications: nil)?.map(\.source) == [.missedCalls])
        #expect(OverviewActivity.shown(conversations: nil, missedCalls: nil, notifications: nil) == nil, "there is no list to tell of")
        #expect(OverviewActivity.shown(conversations: [], missedCalls: nil, notifications: nil) == [])
        #expect(OverviewActivity.shown(conversations: nil, missedCalls: nil, notifications: []) == [])
    }

    @Test func onlyAListKnownToBeEmptyIsAllCaughtUp() {
        func emptiness(_ content: NotificationsContent, _ list: [PhoneNotification] = [], messages: Bool = true) -> OverviewActivity.Emptiness {
            OverviewActivity.emptiness(content: content, notifications: list, messagesShown: messages)
        }
        #expect(emptiness(.empty) == .caughtUp)
        #expect(emptiness(.list) == .caughtUp)
        for unknown in [NotificationsContent.loading, .unavailable, .needsPostNotificationPermission, .turnedOff, .needsAccess, .syncing, .failed("x")] {
            #expect(emptiness(unknown) == .noUnreadMessages, "\(unknown)")
        }
        #expect(emptiness(.list, [notification("sms", at: 1, target: .messaging)]) == .noUnreadMessages, "it is still in the list")
        #expect(emptiness(.empty, messages: false) == .noNotifications)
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

    @Test func newerNotificationsDoNotHideMissedCallsAndMessages() {
        let many = (1...9).map { notification("\($0)", at: Int64($0) * 1000) }
        let missed = OverviewActivity.MissedCalls(unseen: 1, calls: [call(1, "Dad", at: 20)])
        let items = OverviewActivity.items(conversations: [conversation(1, at: 10), conversation(2, at: 30)], missedCalls: missed, notifications: many)
        #expect(items.map(\.source) == [
            .notification(key: "9", packageName: "com.example"), .notification(key: "8", packageName: "com.example"),
            .notification(key: "7", packageName: "com.example"), .conversation(2), .missedCalls,
        ])
    }

    @Test func theAppsWaitingAreNamedOnceNewestFirst() {
        func posted(_ app: String, at ms: Int64, target: NotificationOpenTarget = .notifications) -> PhoneNotification {
            var one = notification("\(app)\(ms)", at: ms, target: target)
            one.packageName = app
            return one
        }
        let list = [posted("mail", at: 1), posted("chat", at: 5), posted("mail", at: 9), posted("sms", at: 8, target: .messaging), posted("maps", at: 3)]
        #expect(OverviewActivity.waitingApps(in: list) == ["mail", "chat", "maps"])
        #expect(OverviewActivity.waitingApps(in: list, limit: 2) == ["mail", "chat"])
    }

    @Test func onlyTheNewestShow() {
        let many = (1...9).map { notification("\($0)", at: Int64($0)) }
        let items = OverviewActivity.items(conversations: nil, notifications: many, limit: 2)
        #expect(items.map(\.source) == [.notification(key: "9", packageName: "com.example"), .notification(key: "8", packageName: "com.example")])
    }
}
