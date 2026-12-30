import PhoneLinkEngine
import Testing
@testable import PhoneLinkKit

struct DockBadgeTests {
    @Test func theBadgeIsTheSumOfWhatWaitsCountedOnce() {
        // (unread messages, unseen missed calls, notifications' open targets, label)
        let cases: [(Int?, Int?, [NotificationOpenTarget], String?)] = [
            (nil, nil, [], nil),
            (0, 0, [], nil),
            (3, 1, [.notifications, .notifications], "6"),
            // A message's or a call's own notification is not counted beside the message or the call.
            (2, 1, [.messaging, .messaging, .calls, .notifications], "4"),
            // While Messages or Calls counts nothing itself, the notification is all that tells of it.
            (nil, 1, [.messaging, .calls], "2"),
            (2, nil, [.messaging, .calls], "3"),
        ]

        for (messages, calls, notifications, label) in cases {
            let sections = DockBadge.Sections(messages: messages, calls: calls, notifications: notifications)
            #expect(DockBadge.label(sections) == label, "messages \(String(describing: messages)), calls \(String(describing: calls)), \(notifications)")
            #expect(AppSection.allCases.reduce(0) { $0 + DockBadge.count(of: $1, in: sections) } == DockBadge.count(sections), "the sections' counts sum to the badge")
        }
    }

    @Test func eachSectionCountsItsOwn() {
        let all = DockBadge.Sections(messages: 2, calls: 1, notifications: [.messaging, .calls, .notifications, .notifications])
        #expect(DockBadge.count(of: .messages, in: all) == 2)
        #expect(DockBadge.count(of: .calls, in: all) == 1)
        #expect(DockBadge.count(of: .notifications, in: all) == 2)
        for section in [AppSection.overview, .contacts, .photos, .apps] {
            #expect(DockBadge.count(of: section, in: all) == 0)
        }

        let off = DockBadge.Sections(messages: nil, calls: nil, notifications: [])
        #expect(AppSection.allCases.allSatisfy { DockBadge.count(of: $0, in: off) == 0 }, "switched off")
    }
}

struct PhoneMenuItemsTests {
    private let nothing = DockBadge.Sections(messages: 0, calls: 0, notifications: [])
    private let all = DockBadge.Sections(messages: 3, calls: 2, notifications: [.notifications, .notifications])

    @Test func aLivePhoneWithNothingWaitingAddsNothing() {
        let items = PhoneMenuItems(sections: nothing, live: true, reconnecting: false)
        #expect(items.connection == nil)
        #expect(items.waiting.isEmpty)
    }

    @Test func everySectionWithSomethingWaitingIsListedInTheSidebarsOrder() {
        let items = PhoneMenuItems(sections: all, live: true, reconnecting: false)
        #expect(items.waiting.map(\.section) == [.notifications, .messages, .calls])
        #expect(items.waiting.map(\.title) == ["2 Notifications", "3 Unread Messages", "2 Missed Calls"])

        let off = DockBadge.Sections(messages: nil, calls: nil, notifications: [.messaging, .calls])
        #expect(PhoneMenuItems(sections: off, live: true, reconnecting: false).waiting.map(\.title) == ["2 Notifications"])
    }

    @Test func aPhoneThatIsNotLiveCanBeReconnected() {
        let offline = PhoneMenuItems(sections: all, live: false, reconnecting: false)
        #expect(offline.connection == .reconnect)
        #expect(offline.waiting.count == 3, "what waits is still there to read")
        #expect(PhoneMenuItems(sections: nothing, live: false, reconnecting: true).connection == .connecting)
        #expect(PhoneMenuItems(sections: nothing, live: true, reconnecting: true).connection == nil)
    }
}
