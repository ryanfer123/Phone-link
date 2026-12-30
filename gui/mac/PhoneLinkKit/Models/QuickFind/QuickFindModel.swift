import Observation

/// Quick Find while it is open: what is typed, the rows found and the selected one.
///
/// The app's lists are read once each time it opens, so typing searches a fixed set and rows do not
/// move under the pointer when the phone syncs.
@MainActor
@Observable
public final class QuickFindModel {
    public var query = "" {
        didSet {
            if query != oldValue { search() }
        }
    }
    public private(set) var sections: [QuickFindSection] = []
    public private(set) var selection: QuickFindItem.Target?

    /// Reads the app's lists (set by the app).
    @ObservationIgnored public var candidates: @MainActor () -> [QuickFindSection] = { [] }
    /// Carries out a row (set by the app).
    @ObservationIgnored public var perform: @MainActor (QuickFindItem.Target) -> Void = { _ in }
    /// Closes the panel (set by the app).
    @ObservationIgnored public var close: @MainActor () -> Void = {}

    @ObservationIgnored private var snapshot: [QuickFindSection] = []

    public init() {}

    private var items: [QuickFindItem] { sections.flatMap(\.items) }

    /// Something was typed and nothing matches it.
    public var foundNothing: Bool {
        sections.isEmpty && !query.allSatisfy(\.isWhitespace)
    }

    /// Starts over with an empty field and the lists as they are now.
    public func open() {
        snapshot = candidates()
        query = ""
        search()
    }

    /// Forgets the lists, so nothing of the phone's is kept while the panel is closed.
    public func closed() {
        snapshot = []
        query = ""
        sections = []
        selection = nil
    }

    public func select(_ target: QuickFindItem.Target) {
        guard items.contains(where: { $0.target == target }) else { return }
        selection = target
    }

    /// Moves the selection by `offset` rows; past either end it continues at the other.
    public func moveSelection(by offset: Int) {
        let items = items
        guard !items.isEmpty else { return }
        guard let current = items.firstIndex(where: { $0.target == selection }) else {
            selection = items.first?.target
            return
        }
        let count = items.count
        selection = items[((current + offset) % count + count) % count].target
    }

    /// Closes the panel and carries out the selected row.
    public func activateSelection() {
        guard let selection else { return }
        activate(selection)
    }

    public func activate(_ target: QuickFindItem.Target) {
        close()
        perform(target)
    }

    private func search() {
        sections = QuickFind.sections(snapshot, query: query)
        selection = sections.first?.items.first?.target
    }
}
