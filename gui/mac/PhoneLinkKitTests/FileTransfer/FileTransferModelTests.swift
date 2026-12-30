import Foundation
import Testing
import PhoneLinkEngine
@testable import PhoneLinkKit

@MainActor
@Suite struct FileTransferModelTests {
    private let api = FileTransferApiFake()
    private let hub = EngineEventHub()
    private let opened = OpenedURLs()
    private let model: FileTransferModel

    init() {
        let opened = opened
        model = FileTransferModel(
            api: api,
            hub: hub,
            open: { opened.opened.append($0) },
            reveal: { opened.revealed.append($0) },
            exists: { !opened.deleted.contains($0) },
            isFolder: { opened.folders.contains($0) }
        )
    }

    private static func settings(
        capable: Bool = true,
        offered: Bool = true,
        share: Bool = true,
        folderShown: Bool = false
    ) -> FileTransferSettings {
        FileTransferSettings(
            shareCapable: capable,
            shareToggleShown: capable,
            shareEnabled: share,
            offeredAsSendTarget: offered,
            folderSettingShown: folderShown,
            receivedFilesFolder: "/Users/u/Downloads/Mobile Devices"
        )
    }

    @Test func theSettingsLoadOnStartAndOnEveryChange() {
        hub.postStarted()
        #expect(model.settings == nil)
        #expect(!model.canSend)
        #expect(model.sendUnavailableReason != nil)

        api.update { $0.settings = .success(Self.settings()) }
        hub.postStarted()
        #expect(model.canSend && model.showsShareToggle && model.shareEnabled && !model.showsFolderSetting)
        #expect(model.sendUnavailableReason == nil)

        api.update { $0.settings = .success(Self.settings(capable: false, offered: false)) }
        hub.post(.fileTransfer(change: .changed))
        #expect(!model.canSend && !model.showsShareToggle)
        #expect(model.sendUnavailableReason?.contains("can't receive") == true)

        api.update { $0.settings = .success(Self.settings(offered: false, share: false, folderShown: true)) }
        hub.post(.resync(feature: .fileTransfer))
        #expect(model.sendUnavailableReason?.contains("turned off") == true)
        #expect(model.showsFolderSetting)
        #expect(model.receivedFilesFolder?.path == "/Users/u/Downloads/Mobile Devices")

        hub.post(.accountRemoved)
        #expect(model.settings == nil)
    }

    @Test func theToggleAndTheFolderWriteAndReadBack() {
        api.update { $0.settings = .success(Self.settings()) }
        hub.postStarted()

        model.shareEnabled = false
        model.changeReceivedFilesFolder(to: URL(fileURLWithPath: "/tmp/received", isDirectory: true))
        #expect(api.shareWrites == [false])
        #expect(api.folderWrites == ["/tmp/received"])

        api.update { $0.setError = .Store(message: "disk") }
        model.shareEnabled = true
        #expect(model.failure?.title == "Couldn't Change the Setting")
    }

    @Test func aWindowSendReportsItsOutcome() async {
        api.update {
            $0.settings = .success(Self.settings())
            $0.sendResult = .success(.sent(count: 2))
        }
        hub.postStarted()
        model.sendFromWindow([URL(fileURLWithPath: "/tmp/a"), URL(fileURLWithPath: "/tmp/b")])
        await model.sending?.value
        #expect(api.sends.map(\.paths) == [["/tmp/a", "/tmp/b"]])
        #expect(api.sends.map(\.origin) == [.window])
        #expect(model.outcome == FileTransferModel.Outcome(title: "Sent", message: "2 files sent to your phone.", succeeded: true, needsPermission: false))

        api.update { $0.sendResult = .success(.failed(failure: .permissionRequired, message: "x")) }
        model.sendFromWindow([URL(fileURLWithPath: "/tmp/a")])
        await model.sending?.value
        #expect(model.outcome?.needsPermission == true)

        api.update { $0.sendResult = .success(.failed(failure: .failed, message: "the transfer channel closed")) }
        model.sendFromWindow([URL(fileURLWithPath: "/tmp/a")])
        await model.sending?.value
        #expect(model.outcome?.message == "The transfer channel closed.")
    }

    /// Files to send, and a phone that takes files.
    private func ready(_ names: String..., result: FileSendResult) -> [URL] {
        api.update {
            $0.settings = .success(Self.settings())
            $0.sendResult = .success(result)
        }
        hub.postStarted()
        return names.map { URL(fileURLWithPath: "/tmp/" + $0) }
    }

    private func send(_ files: [URL]) async {
        model.sendFromWindow(files)
        await model.sending?.value
    }

    private func retry() async {
        model.retryLastSend()
        await model.sending?.value
    }

    @Test func aFailedSendCanBeSentAgainWithTheSameFiles() async {
        let files = ready("a", "b", result: .failed(failure: .metered, message: "x"))
        #expect(!model.canRetry)
        await send(files)
        #expect(model.canRetry)

        await retry()
        #expect(model.canRetry, "failed again")
        api.update { $0.sendResult = .success(.sent(count: 2)) }
        await retry()
        #expect(api.sends.map(\.paths) == Array(repeating: files.map(\.path), count: 3))
        #expect(model.outcome?.succeeded == true)
        #expect(!model.canRetry, "sent")

        await retry()
        #expect(api.sends.count == 3, "nothing to send again")
    }

    @Test(arguments: [FileSendFailure.cancelled, .noFile])
    func aSendThatTheUserEndedOrThatHeldNoFileIsNotOfferedAgain(failure: FileSendFailure) async {
        await send(ready("a", result: .failed(failure: failure, message: "x")))
        #expect(model.outcome?.succeeded == false)
        #expect(!model.canRetry)
    }

    @Test func anotherPhoneForgetsTheFiles() async {
        let files = ready("a", result: .failed(failure: .metered, message: "x"))
        await send(files)
        #expect(model.canRetry)
        hub.postStarted()
        #expect(!model.canRetry && model.outcome == nil, "a phone was selected")

        await send(files)
        hub.post(.phoneChanged)
        #expect(model.canRetry, "only the phone's record changed")
        hub.post(.phoneUnlinked)
        #expect(!model.canRetry && model.outcome == nil)

        // The phone changes while a send runs: its failure does not offer the files to the new one.
        hub.postStarted()
        model.sendFromWindow(files)
        hub.postStarted()
        await model.sending?.value
        #expect(model.outcome?.succeeded == false)
        #expect(!model.canRetry)
    }

    @Test func aGrantedPermissionOffersTheFilesAgainAndSendsNothing() async {
        await send(ready("a", result: .failed(failure: .permissionRequired, message: "x")))
        #expect(model.outcome?.needsPermission == true)

        await model.requestPermission()
        #expect(model.outcome?.title == "Access Allowed")
        #expect(model.outcome?.needsPermission == false)
        #expect(model.outcome?.message.hasSuffix("Your files haven't been sent yet.") == true)
        #expect(model.canRetry)
        #expect(api.sends.count == 1, "the user sends them")
    }

    @Test func aSendThatDeliveredNothingFailedAndCanBeSentAgain() async {
        await send(ready("a", "b", result: .sent(count: 0)))
        #expect(model.outcome?.succeeded == false)
        #expect(model.outcome?.message == "Your phone didn't receive any of the files.")
        #expect(model.canRetry)
    }

    @Test func aSendThatDeliveredSomeFilesSaysSoAndIsNotRepeated() async {
        await send(ready("a", "b", "c", result: .sent(count: 2)))
        #expect(model.outcome?.title == "Some Files Weren't Sent")
        #expect(model.outcome?.succeeded == false)
        #expect(model.outcome?.message == "2 of 3 files were sent. Check on your phone which ones arrived.")
        #expect(!model.canRetry, "it is not known which arrived")

        // The phone takes no folders: one among the files is not a file that is missing.
        let files = ready("a", "folder", result: .sent(count: 1))
        opened.folders.insert(files[1])
        await send(files)
        #expect(model.outcome?.title == "Sent")
    }

    @Test func aDeletedFileIsLeftOutAndTheOutcomeSaysSo() async {
        let files = ready("a", "b", "c", "d", result: .failed(failure: .metered, message: "x"))
        await send(files)
        // One is gone at the first retry, one more at the second.
        opened.deleted.insert(files[0])
        await retry()
        #expect(api.sends.last?.paths == files.dropFirst().map(\.path))
        opened.deleted.insert(files[3])
        api.update { $0.sendResult = .success(.sent(count: 2)) }
        await retry()
        #expect(api.sends.last?.paths == [files[1].path, files[2].path])
        #expect(model.outcome?.message == "2 files sent to your phone. 2 files are no longer on this Mac and were left out.")

        api.update { $0.sendResult = .success(.failed(failure: .metered, message: "x")) }
        await send([files[1]])
        opened.deleted.insert(files[1])
        await retry()
        #expect(api.sends.count == 4, "nothing is left to send")
        #expect(model.outcome?.message == "The files are no longer on this Mac.")
        #expect(!model.canRetry)
    }

    @Test func theProgressAndTheStatusFollowTheTransfers() {
        api.update {
            $0.settings = .success(Self.settings())
            $0.transfers = FileTransfers(
                send: FileSendProgress(phase: .sending, fileNames: ["a"], bytesDone: 25, bytesTotal: 100),
                receive: FileReceiveProgress(starting: false, fileNames: ["x.jpg", "y.jpg"], bytesDone: 0, bytesTotal: 10)
            )
        }
        hub.postStarted()
        #expect(model.isSending)
        #expect(model.sendFraction == 0.25)
        #expect(model.receiveStatus == "Receiving 2 files")

        api.update {
            $0.transfers = FileTransfers(
                send: FileSendProgress(phase: .preparing, fileNames: ["a"], bytesDone: 0, bytesTotal: 100),
                receive: nil
            )
        }
        hub.post(.fileTransfer(change: .changed))
        #expect(model.sendFraction == nil)
        #expect(model.sendStatus == "Waiting for your phone…")
        #expect(model.receiveStatus == nil)
    }

    @Test func aReceivedNotificationOpensTheFileOrTheFolder() {
        hub.post(.fileTransfer(change: .openFile(path: "/d/a.jpg")))
        hub.post(.fileTransfer(change: .revealInFinder(path: "/d")))
        #expect(opened.opened.map(\.path) == ["/d/a.jpg", "/d"])
    }
}

@MainActor
private final class OpenedURLs {
    var opened: [URL] = []
    var revealed: [URL] = []
    var deleted: Set<URL> = []
    var folders: Set<URL> = []
}

private final class FileTransferApiFake: FileTransferApiProtocol, @unchecked Sendable {
    struct Store {
        var settings: Result<FileTransferSettings, FeatureApiError> = .failure(.NotStarted)
        var transfers = FileTransfers(send: nil, receive: nil)
        var setError: FeatureApiError?
        var shareWrites: [Bool] = []
        var folderWrites: [String] = []
        var sendResult: Result<FileSendResult, FeatureApiError> = .success(.sent(count: 1))
        var sends: [(paths: [String], origin: FileSendOrigin)] = []
        var cancels = 0
        var permission: Result<FilePermissionResult, FeatureApiError> = .success(.granted)
    }

    private let lock = NSLock()
    private var store = Store()

    func update(_ change: (inout Store) -> Void) {
        lock.withLock { change(&store) }
    }

    var shareWrites: [Bool] { lock.withLock { store.shareWrites } }
    var folderWrites: [String] { lock.withLock { store.folderWrites } }
    var sends: [(paths: [String], origin: FileSendOrigin)] { lock.withLock { store.sends } }

    func settings() throws -> FileTransferSettings {
        try lock.withLock { store.settings }.get()
    }

    func transfers() throws -> FileTransfers {
        lock.withLock { store.transfers }
    }

    func setShareEnabled(on: Bool) throws {
        let error: FeatureApiError? = lock.withLock {
            if store.setError == nil { store.shareWrites.append(on) }
            return store.setError
        }
        if let error { throw error }
    }

    func setReceivedFilesFolder(path: String) throws {
        let error: FeatureApiError? = lock.withLock {
            if store.setError == nil { store.folderWrites.append(path) }
            return store.setError
        }
        if let error { throw error }
    }

    func send(paths: [String], origin: FileSendOrigin) async throws -> FileSendResult {
        try lock.withLock {
            store.sends.append((paths, origin))
            return store.sendResult
        }.get()
    }

    func cancelSend() throws {
        lock.withLock { store.cancels += 1 }
    }

    func requestPermission() async throws -> FilePermissionResult {
        try lock.withLock { store.permission }.get()
    }
}
