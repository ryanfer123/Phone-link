import PhoneLinkEngine
import Testing
@testable import PhoneLinkKit

@MainActor
struct QuickFindTests {
    private static let settings = QuickFindItem(.action(.settings), title: "Settings", symbol: "gearshape")
    private static let screen = QuickFindItem(.action(.phoneScreen), title: "Open Phone Screen", symbol: "iphone")

    private func contact(_ id: Int64, _ name: String, _ terms: [String] = []) -> QuickFindItem {
        QuickFind.items(contacts: [ContactListItem(contactId: id, name: name, hasThumbnail: false, searchTerms: terms)])[0]
    }

    private func titles(_ sections: [QuickFindSection]) -> [String] {
        sections.flatMap(\.items).map(\.title)
    }

    @Test func beforeTypingItShowsTheCommandsAndTheLatestConversations() {
        let conversations = QuickFind.items(conversations: (1...5).map { conversation($0, "Person \($0)") })
        let sections = QuickFind.sections([
            QuickFindSection(.actions, [QuickFindItem(.action(.section(.photos)), title: "Photos"), Self.settings]),
            QuickFindSection(.messages, conversations),
            QuickFindSection(.contacts, [contact(1, "Alex")]),
        ], query: "  ")
        #expect(sections.map(\.group) == [.actions, .messages])
        #expect(titles(sections) == ["Settings", "Person 1", "Person 2", "Person 3"])
    }

    @Test func betterMatchesComeFirst() {
        let found = QuickFind.sections([QuickFindSection(.contacts, [
            contact(1, "Someone Else", ["Sam's plumber"]),
            contact(2, "Rosamund"),
            contact(3, "Uncle Sam"),
            contact(4, "Sam Lee"),
        ])], query: "sam")
        #expect(titles(found) == ["Sam Lee", "Uncle Sam", "Rosamund", "Someone Else"])
    }

    @Test func theGroupWithTheBestMatchIsOnTop() {
        let found = QuickFind.sections([
            QuickFindSection(.actions, [Self.screen]),
            QuickFindSection(.apps, QuickFind.items(apps: [PhoneAppItem(packageName: "com.phone", name: "Phone", version: "1", hasIcon: false, favorite: false)])),
        ], query: "phone")
        #expect(found.map(\.group) == [.apps, .actions])
    }

    @Test func everyWordMustMatchAndCaseAndAccentsDoNotMatter() {
        let candidates = [QuickFindSection(.contacts, [contact(1, "Zoë Martin", ["Bakery"])])]
        #expect(titles(QuickFind.sections(candidates, query: "ZOE")) == ["Zoë Martin"])
        #expect(titles(QuickFind.sections(candidates, query: "bakery zoe")) == ["Zoë Martin"])
        #expect(QuickFind.sections(candidates, query: "zoe garage").isEmpty)
    }

    @Test func digitsFindANumberWrittenWithSeparators() {
        let candidates = [QuickFindSection(.contacts, [contact(1, "Alex", ["+1 (555) 010-1234"])])]
        #expect(titles(QuickFind.sections(candidates, query: "5550101")) == ["Alex"])
    }

    @Test func aGroupShowsAtMostFiveRows() {
        let many = (1...9).map { contact($0, "Alex \($0)") }
        #expect(QuickFind.sections([QuickFindSection(.contacts, many)], query: "alex")[0].items.count == QuickFind.groupLimit)
    }

    @Test func hiddenConversationsAndNamelessContactsAreNotOffered() {
        #expect(QuickFind.items(conversations: [conversation(1, "Alex", hidden: true)]).isEmpty)
        #expect(QuickFind.items(contacts: [ContactListItem(contactId: 1, name: "", hasThumbnail: false, searchTerms: [])]).isEmpty)
    }

    // MARK: - The open panel

    private func makeModel() -> QuickFindModel {
        let model = QuickFindModel()
        let sections = [QuickFindSection(.actions, [Self.screen, Self.settings]), QuickFindSection(.contacts, [contact(7, "Alex")])]
        model.candidates = { sections }
        model.open()
        return model
    }

    @Test func theSelectionFollowsTheSearchAndWrapsAround() {
        let model = makeModel()
        #expect(model.selection == .action(.phoneScreen))
        model.moveSelection(by: -1)
        #expect(model.selection == .action(.settings))
        model.moveSelection(by: 1)
        #expect(model.selection == .action(.phoneScreen))

        model.query = "alex"
        #expect(model.selection == .contact(id: 7, hasPhoto: false))
        model.query = "nobody"
        #expect(model.selection == nil && model.foundNothing)
        model.moveSelection(by: 1)
        #expect(model.selection == nil)
    }

    @Test func openingARowClosesThePanelFirst() {
        let model = makeModel()
        var events: [String] = []
        model.close = { [weak model] in
            events.append("close")
            model?.closed()
        }
        model.perform = { events.append("perform \($0)") }
        model.query = "settings"
        model.activateSelection()
        #expect(events == ["close", "perform \(QuickFindItem.Target.action(.settings))"])
        #expect(model.sections.isEmpty && model.query.isEmpty && !model.foundNothing)

        model.activateSelection()
        #expect(events.count == 2, "nothing is selected once closed")
    }
}

private func conversation(_ id: Int64, _ name: String, hidden: Bool = false) -> Conversation {
    Conversation(
        threadId: id,
        recipients: [MessageContact(address: "+1555010\(id)", name: name, contactId: nil, photoContactId: nil)],
        isGroup: false,
        latestMs: 0,
        preview: nil,
        unread: 0,
        muted: false,
        hidden: hidden,
        canReply: true,
        attachmentsAllowed: true,
        activeSubscription: -1,
        maxTextLength: nil,
        maxRecipients: nil
    )
}
