import Foundation
import Testing
@testable import PhoneLinkKit

struct GoogleDriveTests {
    @Test func prepareUsesOneExistingAccountAndNeverMovesOldFiles() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let account = root.appendingPathComponent("GoogleDrive-test")
        try fm.createDirectory(at: account, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        #expect(throws: (any Error).self) { try GoogleDriveDestination.prepare(under: root) }
        let drive = account.appendingPathComponent("My Drive")
        try fm.createDirectory(at: drive, withIntermediateDirectories: false)
        let folder = try GoogleDriveDestination.prepare(under: root)
        #expect(folder.resolvingSymlinksInPath().path == drive.appendingPathComponent("Phone Link").resolvingSymlinksInPath().path)
        #expect(GoogleDriveDestination.isDriveFolder(folder, under: root))
        #expect(!GoogleDriveDestination.isDriveFolder(root.appendingPathComponent("Downloads"), under: root))
        let item = folder.appendingPathComponent("sample")
        try Data([1, 2, 3]).write(to: item)
        _ = try GoogleDriveDestination.prepare(under: root)
        #expect(try Data(contentsOf: item) == Data([1, 2, 3]))
        try fm.createDirectory(at: root.appendingPathComponent("GoogleDrive-another"), withIntermediateDirectories: false)
        #expect(throws: (any Error).self) { try GoogleDriveDestination.prepare(under: root) }
    }

    @Test func rejectsLinkedDestination() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let drive = root.appendingPathComponent("GoogleDrive-test/My Drive")
        try fm.createDirectory(at: drive, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        try fm.createSymbolicLink(at: drive.appendingPathComponent("Phone Link"), withDestinationURL: root)
        #expect(throws: (any Error).self) { try GoogleDriveDestination.prepare(under: root) }
    }
}
