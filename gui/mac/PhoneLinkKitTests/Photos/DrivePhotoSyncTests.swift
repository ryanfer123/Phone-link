import CoreGraphics
import Foundation
import ImageIO
import os
import Testing
import UniformTypeIdentifiers
import PhoneLinkEngine
@testable import PhoneLinkKit

/// A temporary folder in place of this Mac's CloudStorage folder: no test touches the real one.
private struct FakeCloud {
    let root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
        .appendingPathComponent("DrivePhotoSyncTests-\(UUID().uuidString)", isDirectory: true)

    init(accounts: [String]) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for account in accounts { try add(account) }
    }

    func add(_ account: String) throws {
        try FileManager.default.createDirectory(at: drive(account), withIntermediateDirectories: true)
    }

    func drive(_ account: String) -> URL {
        root.appendingPathComponent("GoogleDrive-\(account)/My Drive", isDirectory: true)
    }

    func setWritable(_ writable: Bool, _ folder: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: writable ? 0o755 : 0o555], ofItemAtPath: folder.path)
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}

struct DriveAlbumErrorTests {
    private func failure(_ cloud: FakeCloud, account: String? = nil, create: Bool = true) async -> DriveAlbumError? {
        do {
            _ = try await DriveAlbum(root: cloud.root).folder(for: "phone", account: account, create: create)
            return nil
        } catch {
            return error as? DriveAlbumError
        }
    }

    @Test func eachProblemHasItsOwnError() async throws {
        let none = try FakeCloud(accounts: [])
        defer { none.remove() }
        #expect(await failure(none) == .driveNotFound)
        try FileManager.default.removeItem(at: none.root)
        #expect(await failure(none) == .driveNotFound, "no CloudStorage folder at all")

        let one = try FakeCloud(accounts: ["a"])
        defer { one.remove() }
        #expect(await failure(one, create: false) == .noAlbum)
        #expect(try FileManager.default.contentsOfDirectory(atPath: one.drive("a").path).isEmpty)
        #expect(await failure(one, account: "another") == .accountMissing)
        #expect(await failure(one) == nil)
        #expect(await failure(one, create: false) == nil)

        let two = try FakeCloud(accounts: ["a", "b"])
        defer { two.remove() }
        #expect(await failure(two) == .severalAccounts)

        let closed = try FakeCloud(accounts: ["a"])
        defer { closed.remove() }
        try FileManager.default.removeItem(at: closed.drive("a"))
        #expect(await failure(closed) == .driveNotFound)

        // Drive runs, and names the folder in a language not known here.
        try cloudFolder("Shared drives", in: closed)
        #expect(await failure(closed) == .myDriveNotFound)
    }

    private func cloudFolder(_ name: String, in cloud: FakeCloud) throws {
        let account = cloud.drive("a").deletingLastPathComponent()
        try FileManager.default.createDirectory(at: account.appendingPathComponent(name), withIntermediateDirectories: false)
    }

    @Test(arguments: ["내 드라이브", "Meine Ablage"])
    func myDriveIsFoundByItsNameInTheUsersLanguage(name: String) async throws {
        let cloud = try FakeCloud(accounts: ["a"])
        defer { cloud.remove() }
        try FileManager.default.removeItem(at: cloud.drive("a"))
        try cloudFolder(name, in: cloud)
        #expect(GoogleDriveDestination.availability(under: cloud.root) == .ready)

        let album = DriveAlbum(root: cloud.root)
        let folder = try await album.folder(for: "phone", account: nil, create: true)
        #expect(folder.pathComponents.contains(name))
        #expect(try await album.list(folder).isEmpty, "the album's own check of the path takes it too")
        #expect(try GoogleDriveDestination.prepare(under: cloud.root).deletingLastPathComponent().lastPathComponent == name)
    }

    @Test func aFolderThatCannotBeWrittenToIsSaidSo() async throws {
        let cloud = try FakeCloud(accounts: ["a"])
        defer { cloud.remove() }
        try cloud.setWritable(false, cloud.drive("a"))
        #expect(await failure(cloud) == .notWritable)
        try cloud.setWritable(true, cloud.drive("a"))

        let album = try await DriveAlbum(root: cloud.root).folder(for: "phone", account: nil, create: true)
        try cloud.setWritable(false, album)
        #expect(await failure(cloud) == .notWritable)
        #expect(await failure(cloud, create: false) == nil, "its photos still show")
        try cloud.setWritable(true, album)
    }

    @Test func theErrorsReadDifferently() {
        let errors: [DriveAlbumError] = [.driveNotFound, .myDriveNotFound, .severalAccounts, .accountMissing, .notWritable, .noAlbum]
        #expect(Set(errors.map(\.localizedDescription)).count == errors.count)
    }

    @Test func driveIsOfferedForReceivedFilesOnlyWithOneAccount() throws {
        for (accounts, offered) in [([], GoogleDriveDestination.Availability.none), (["a"], .ready), (["a", "b"], .needsChoice)] {
            let cloud = try FakeCloud(accounts: accounts)
            defer { cloud.remove() }
            #expect(GoogleDriveDestination.availability(under: cloud.root) == offered)
            for account in accounts {
                try FileManager.default.removeItem(at: cloud.drive(account))
                #expect(GoogleDriveDestination.availability(under: cloud.root) == .needsChoice, "Drive is closed")
            }
        }
    }
}

@MainActor
struct DrivePhotoSyncTests {
    @MainActor private struct Rig {
        let cloud: FakeCloud
        let api = SyncPhotosApi(noPointer: .init())
        let sync: DrivePhotoSync
        private let controller: EngineController

        init(accounts: [String]) async throws {
            cloud = try FakeCloud(accounts: accounts)
            let hub = EngineEventHub()
            controller = EngineController(engine: SyncEngine(photosApi: api), hub: hub)
            sync = DrivePhotoSync(
                controller: controller, hub: hub, album: DriveAlbum(root: cloud.root),
                defaults: MemoryDefaults()
            )
            controller.start()
            await controller.pendingStart?.value
            await settle()
        }

        /// Until the sync has nothing more to do.
        func settle() async {
            for _ in 0 ..< 1_000 where sync.busy { try? await Task.sleep(for: .milliseconds(5)) }
            #expect(!sync.busy)
        }

        func add(_ ids: Int64...) async throws {
            sync.add(try api.gallery().filter { ids.contains($0.id) }.map(PhotosGridItem.init))
            await settle()
        }
    }

    @Test func addingSaysWhatCameOfIt() async throws {
        let rig = try await Rig(accounts: ["a"])
        defer { rig.cloud.remove() }
        #expect(rig.sync.addResult == nil && rig.sync.issue == nil && !rig.sync.isFirstCheck)

        try await rig.add(1, 2)
        #expect(rig.sync.addResult == .added(2))
        #expect(rig.sync.status == "2 photos added")
        #expect(rig.sync.summary == "Photo sync is off", "Overview does not go on about an add")
        #expect(rig.sync.items.count == 2)

        try await rig.add(1, 2)
        #expect(rig.sync.addResult == .alreadyInDrive)
        #expect(rig.sync.status == "Already in Drive")

        // A new one among those that were there before counts alone.
        try await rig.add(2, 3)
        #expect(rig.sync.addResult == .added(1))
        #expect(rig.sync.items.count == 3)
        rig.sync.dismissAddResult()
        #expect(rig.sync.addResult == nil)
    }

    @Test func aProblemIsNamedAndTryingAgainFinishesTheAdd() async throws {
        let rig = try await Rig(accounts: [])
        defer { rig.cloud.remove() }

        try await rig.add(1)
        #expect(rig.sync.issue == DriveAlbumError.driveNotFound.errorDescription)
        #expect(rig.sync.summary == "Check Google Drive")
        #expect(rig.sync.addResult == nil)

        try rig.cloud.add("a")
        try rig.cloud.add("b")
        rig.sync.refresh()
        #expect(rig.sync.issue != nil, "it stays while Drive is checked again")
        await rig.settle()
        #expect(rig.sync.issue == DriveAlbumError.severalAccounts.errorDescription)

        try FileManager.default.removeItem(at: rig.cloud.root.appendingPathComponent("GoogleDrive-b"))
        try rig.cloud.setWritable(false, rig.cloud.drive("a"))
        rig.sync.refresh()
        await rig.settle()
        #expect(rig.sync.issue == DriveAlbumError.notWritable.errorDescription)

        try rig.cloud.setWritable(true, rig.cloud.drive("a"))
        rig.sync.refresh()
        await rig.settle()
        #expect(rig.sync.issue == nil && rig.sync.addResult == .added(1))
    }

    @Test func aPhotoThatDoesNotArriveIsTriedAgainBeforeTheResultShows() async throws {
        let rig = try await Rig(accounts: ["a"])
        defer { rig.cloud.remove() }
        rig.api.missing.withLock { $0 = [2] }
        try await rig.add(1, 2)
        #expect(rig.sync.issue == "Some photos need another try" && rig.sync.addResult == nil)

        rig.api.missing.withLock { $0 = [] }
        rig.sync.refresh()
        await rig.settle()
        #expect(rig.sync.issue == nil && rig.sync.addResult == .added(2))
    }
}

/// Kept in memory only: a suite of its own would leave a file in `~/Library/Preferences`.
private final class MemoryDefaults: UserDefaults, @unchecked Sendable {
    private var values: [String: Any] = [:]

    init() {
        super.init(suiteName: nil)!
    }

    override func object(forKey defaultName: String) -> Any? { values[defaultName] }
    override func string(forKey defaultName: String) -> String? { values[defaultName] as? String }
    override func stringArray(forKey defaultName: String) -> [String]? { values[defaultName] as? [String] }
    override func set(_ value: Any?, forKey defaultName: String) { values[defaultName] = value }
}

/// The phone's photos, each with the same small image.
private final class SyncPhotosApi: PhotosApi, @unchecked Sendable {
    /// The photos the phone does not send.
    let missing = OSAllocatedUnfairLock(initialState: Set<Int64>())

    private static let image: Data = {
        let data = NSMutableData()
        let context = CGContext(data: nil, width: 6, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let writer = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(writer, context.makeImage()!, nil)
        CGImageDestinationFinalize(writer)
        return data as Data
    }()

    override func state() throws -> PhotosState {
        PhotosState(
            enabled: true, consent: true, photosPermission: true, fullAccessReminder: false,
            deletionAllowed: true, deleteAvailable: true, syncing: false, upToDate: true, lastSyncMs: nil
        )
    }

    override func gallery() throws -> [Photo] {
        (1 ... 3).map {
            Photo(
                id: $0, name: "Photo\($0).png", takenMs: 1_700_000_000_000 + $0, modifiedMs: 1, mimeType: "image/png",
                width: 6, height: 4, size: 100, hasThumbnail: true, hasFull: false, deleteState: .none
            )
        }
    }

    override func imageForSync(phoneId: String, id: Int64, modifiedMs: Int64) async throws -> Data? {
        missing.withLock { $0.contains(id) } ? nil : Self.image
    }
}

private final class SyncPhoneApi: PhoneApi, @unchecked Sendable {
    override func info() throws -> PhoneInfo {
        PhoneInfo(
            id: "phone", name: "Test Phone", manufacturer: nil, model: nil, osVersion: nil, connected: true,
            allFeaturesDisabled: false, needsLinkToWindowsUpdate: false, needsAppUpdate: false
        )
    }

    override func phones() throws -> [PhoneChoice] {
        [PhoneChoice(id: "phone", name: "Test Phone", model: nil, lastSeen: 0, selected: true)]
    }
}

/// A running engine with a connected phone; only its photos answer. The other feature objects have no
/// Rust object behind them and must not be called.
private final class SyncEngine: EngineProtocol, Sendable {
    let photosApi: SyncPhotosApi

    init(photosApi: SyncPhotosApi) {
        self.photosApi = photosApi
    }

    func photos() -> PhotosApi { photosApi }
    func phone() -> PhoneApi { SyncPhoneApi(noPointer: .init()) }
    func clipboard() -> ClipboardApi { ClipboardApi(noPointer: .init()) }
    func contacts() -> ContactsApi { ContactsApi(noPointer: .init()) }
    func calling() -> CallingApi { CallingApi(noPointer: .init()) }
    func deviceStatus() -> DeviceStatusApi { DeviceStatusApi(noPointer: .init()) }
    func messaging() -> MessagingApi { MessagingApi(noPointer: .init()) }
    func notifications() -> NotificationsApi { NotificationsApi(noPointer: .init()) }
    func remoteControl() -> RemoteControlApi { RemoteControlApi(noPointer: .init()) }
    func audio() -> AudioApi { AudioApi(noPointer: .init()) }
    func hotspot() -> HotspotApi { HotspotApi(noPointer: .init()) }
    func wallpaper() -> WallpaperApi { WallpaperApi(noPointer: .init()) }
    func remoteSnipping() -> RemoteSnippingApi { RemoteSnippingApi(noPointer: .init()) }
    func fileTransfer() -> FileTransferApi { FileTransferApi(noPointer: .init()) }
    func phoneFiles() -> PhoneFilesApi { PhoneFilesApi(noPointer: .init()) }
    func connectedCamera() -> ConnectedCameraApi { ConnectedCameraApi(noPointer: .init()) }
    func phoneApps() -> PhoneAppsApi { PhoneAppsApi(noPointer: .init()) }
    func screenMirroring() -> ScreenMirroringApi { ScreenMirroringApi(noPointer: .init()) }
    func pairing() -> PairingApi { PairingApi(noPointer: .init()) }

    func start() async throws -> EngineStatus { status() }
    func status() -> EngineStatus {
        EngineStatus(ownDeviceId: "pc", phoneId: "phone", phoneConnected: true, needsPhoneSelection: false)
    }

    func deviceRegistration() -> DeviceRegistration? { nil }
    func notificationResponse(id: String, userInfo: [String: String], response: NotificationResponse) throws {}
    func refresh() throws {}
    func setForeground(foreground: Bool) {}
    func signOut() async throws {}
    func completeWebSignIn(requestId: String, resultJson: String) {}
    func cancelWebSignIn(requestId: String, declined: Bool) {}
    func resetDeviceRegistration() async throws {}
    func stop() async throws {}
    func systemEvent(event: SystemEvent) {}
    func version() -> String { "test" }
}
