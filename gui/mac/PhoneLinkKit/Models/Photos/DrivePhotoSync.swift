import AppKit
import Observation
import PhoneLinkEngine

/// What came of adding photos to Drive by hand.
public enum DriveAddResult: Equatable, Sendable {
    case added(Int)
    /// Every one was there before.
    case alreadyInDrive

    public var text: String {
        switch self {
        case let .added(count): String(localized: "\(count) photos added")
        case .alreadyInDrive: String(localized: "Already in Drive")
        }
    }
}

/// One worker per selected phone. Only dates, a hashed account binding, and
/// version receipts persist in preferences. The album itself lives in Drive.
@MainActor @Observable
public final class DrivePhotoSync {
    public let album: DriveAlbum
    public private(set) var items: [DrivePhoto] = []
    public private(set) var folder: URL?
    public private(set) var since: Int64?
    public private(set) var copying = false
    public private(set) var busy = false
    /// What keeps the photos from Drive, and what to do about it.
    public var issue: String? { problem?.text }
    private var problem: Problem?
    public private(set) var remaining = 0
    /// What came of the last `add`, once each of its photos is in Drive.
    public private(set) var addResult: DriveAddResult?
    /// The album is being read for the first time: whether it holds photos is not known yet.
    public private(set) var isFirstCheck = false
    @ObservationIgnored private var checked = false
    public var enabled: Bool { since != nil }
    public var online: Bool { controller.connected && !controller.allFeaturesDisabled }
    /// Photos can be added by hand now.
    public var canAdd: Bool { online && !copying }
    public var status: String {
        if let issue { return issue }
        if copying || (busy && !manual.isEmpty) { return String(localized: "Adding to Drive…") }
        return addResult?.text ?? idleStatus
    }

    private var idleStatus: String {
        if !enabled { return String(localized: "Photo sync is off") }
        if !online { return String(localized: "Waiting for phone") }
        if busy { return String(localized: "Checking Drive…") }
        return String(localized: "New photos sync to Drive")
    }

    /// `status` for a place with room for a few words, and without what came of an `add`, which shows
    /// where the photos were added.
    public var summary: String {
        if let problem { return problem.short }
        return addResult == nil || copying ? status : idleStatus
    }

    private struct Problem {
        let text: String
        let short: String
    }

    private let controller: EngineController
    private let defaults: UserDefaults
    private var phoneID = ""
    private var device = ""
    private var preference: String { "photoDrive.v1." + device }
    private var manual = Set<String>()
    /// The photos of the `add`s whose result is still to come, and how many of them were copied, or
    /// were there before.
    private var adding = Set<String>()
    private var addedCount = 0
    private var presentCount = 0
    private var revision = 0
    private var repeatRequested = false
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var periodic: Task<Void, Never>?

    public init(controller: EngineController, hub: EngineEventHub,
                album: DriveAlbum = DriveAlbum(), defaults: UserDefaults = .standard) {
        self.controller = controller
        self.defaults = defaults
        self.album = album
        hub.onStart { [weak self] in self?.refresh() }
        hub.onEvent { [weak self] event in
            switch event {
            case .phoneUnlinked, .accountRemoved: self?.reset()
            case .phoneChanged, .phoneSession, .allFeaturesDisabled, .photos(.galleryChanged),
                 .photos(.stateChanged), .resync(feature: .photos):
                self?.refresh()
            default: break
            }
        }
        periodic = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(90))
                guard let self, !Task.isCancelled else { return }
                if self.enabled || !self.manual.isEmpty { self.refresh() }
            }
        }
    }

    private func cancel() {
        revision += 1
        work?.cancel()
        work = nil
        busy = false
        copying = false
        isFirstCheck = false
        repeatRequested = false
        remaining = 0
        manual.removeAll()
        forgetAdding()
        addResult = nil
        problem = nil
    }

    private func forgetAdding() {
        adding.removeAll()
        addedCount = 0
        presentCount = 0
    }

    public func reset() {
        cancel()
        phoneID = ""
        device = ""
        folder = nil
        items = []
        since = nil
        checked = false
    }

    private func bind() -> Bool {
        guard controller.phase == .running, let id = controller.phone?.id, !id.isEmpty else {
            reset()
            return false
        }
        if phoneID != id {
            reset()
            phoneID = id
            device = SyncPhoto.digest(id.lowercased())
            since = (defaults.object(forKey: preference + ".since") as? NSNumber)?.int64Value
        }
        return true
    }

    public func setEnabled(_ on: Bool) {
        guard bind(), on != enabled else { return }
        cancel()
        since = on ? Int64(Date().timeIntervalSince1970 * 1000) : nil
        if let since {
            // Existing items with an incorrect future timestamp stay manual.
            let existing = (try? controller.photos.gallery()) ?? []
            let future = existing.filter { $0.takenMs >= since }.map { Self.version($0).key }
            defaults.set(future, forKey: preference + ".existing")
        }
        defaults.set(since, forKey: preference + ".since")
        refresh()
    }

    /// Copies the photos to Drive; `addResult` says what came of it.
    public func add(_ selection: [PhotosGridItem]) {
        guard bind(), online else { return }
        let keys = selection.filter { $0.photo.deleteState == .none }.map { Self.version($0.photo).key }
        guard !keys.isEmpty else { return }
        manual.formUnion(keys)
        adding.formUnion(keys)
        addResult = nil
        refresh()
    }

    /// The user went on: what came of the last `add` need not show any more.
    public func dismissAddResult() {
        addResult = nil
    }

    /// The result of the `add`s, once none of their photos is still to be copied. None when a photo left
    /// the phone meanwhile and no other was added.
    private func finishAdding() {
        guard !adding.isEmpty, manual.isDisjoint(with: adding) else { return }
        if addedCount > 0 {
            addResult = .added(addedCount)
        } else if presentCount > 0 {
            addResult = .alreadyInDrive
        }
        forgetAdding()
    }

    public func reveal() {
        if let folder { NSWorkspace.shared.open(folder) }
    }

    private static func version(_ p: Photo) -> SyncPhoto {
        SyncPhoto(id: p.id, taken: p.takenMs, modified: p.modifiedMs, size: p.size)
    }

    public func refresh() {
        guard bind() else { return }
        if busy { repeatRequested = true; return }
        let generation = revision
        busy = true
        work = Task { [weak self] in
            guard let self else { return }
            repeat {
                self.repeatRequested = false
                await self.transfer(generation)
                guard self.revision == generation else { return }
            } while self.repeatRequested && !Task.isCancelled
            self.busy = false
            self.work = nil
        }
    }

    private func transfer(_ generation: Int) async {
        let prefix = preference
        let account = defaults.string(forKey: prefix + ".account")
        let active = enabled || !manual.isEmpty
        guard active || account != nil else {
            problem = nil
            return
        }
        isFirstCheck = !checked
        // The last problem stays until the album proves readable, so trying again doesn't flash a state
        // between.
        defer {
            if generation == revision {
                copying = false
                remaining = 0
                checked = true
                isFirstCheck = false
                finishAdding()
            }
        }
        do {
            let destination = try await album.folder(for: device, account: account, create: active)
            let binding = await album.accountKey(for: destination)
            let current = try await album.list(destination)
            guard generation == revision else { return }
            problem = nil
            defaults.set(binding, forKey: prefix + ".account")
            folder = destination
            if items != current { items = current }
            checked = true
            isFirstCheck = false
            guard active, online else { return }
            let api = controller.photos
            let state = try api.state()
            guard state.enabled && state.consent && state.photosPermission else {
                problem = Problem(text: String(localized: "Allow photo access on your phone"), short: String(localized: "Allow on phone"))
                return
            }
            let candidates = try api.gallery().filter { $0.deleteState == .none }.map(Self.version)
            let present = Set(current.map(\.key))
            presentCount += manual.intersection(adding).intersection(present).count
            manual.subtract(present)
            manual.formIntersection(candidates.map(\.key))
            var receipts = Set(defaults.stringArray(forKey: prefix + ".saved") ?? [])
            receipts.formUnion(present)
            receipts.formUnion(defaults.stringArray(forKey: prefix + ".existing") ?? [])
            let now = Int64(Date().timeIntervalSince1970 * 1000)
            let batch = candidates.filter { $0.eligible(after: since, now: now, selected: manual, saved: receipts) }
                .sorted { manual.contains($0.key) && !manual.contains($1.key) }
            remaining = batch.count
            copying = !batch.isEmpty
            for photo in batch {
                guard generation == revision, online, controller.phone?.id == phoneID else { return }
                do {
                    guard let data = try await api.imageForSync(phoneId: phoneID, id: photo.id, modifiedMs: photo.modified),
                          !data.isEmpty else { throw CocoaError(.fileReadUnknown) }
                    guard generation == revision, online, controller.phone?.id == phoneID else { return }
                    let item = try await album.put(data, photo: photo, in: destination)
                    guard generation == revision else { return }
                    if manual.remove(photo.key) != nil, adding.contains(photo.key) {
                        addedCount += 1
                    }
                    receipts.insert(photo.key)
                    defaults.set(Array(receipts), forKey: prefix + ".saved")
                    if !items.contains(where: { $0.id == item.id }) {
                        items.insert(item, at: items.firstIndex { $0.date < item.date } ?? items.endIndex)
                    }
                } catch {
                    guard generation == revision else { return }
                    // The next photo would fail the same way.
                    if error as? DriveAlbumError == .notWritable { throw error }
                    problem = Problem(text: String(localized: "Some photos need another try"), short: String(localized: "Some photos not added"))
                }
                remaining -= 1
            }
        } catch DriveAlbumError.noAlbum {
            guard generation == revision else { return }
            problem = nil
            folder = nil
            items = []
        } catch {
            guard generation == revision else { return }
            // Its own sentence, else (a folder replaced by a link, say) where to look.
            problem = Problem(
                text: (error as? DriveAlbumError)?.errorDescription ?? String(localized: "Check Google Drive for desktop"),
                short: String(localized: "Check Google Drive")
            )
        }
    }
}
