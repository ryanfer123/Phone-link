import Foundation
import Testing
import ImageIO
import UniformTypeIdentifiers
import CoreGraphics
@testable import PhoneLinkKit

struct DriveAlbumTests {
    let photo = SyncPhoto(id: 28, taken: 1_700_000_001_000, modified: 1_700_000_001_500, size: 200)
    @Test func cutoffAndManualImportAreIndependent() {
        let t = photo.taken
        #expect(photo.eligible(after: t, now: t, selected: [], saved: []))
        #expect(!photo.eligible(after: t+1, now: t+10, selected: [], saved: []))
        #expect(!photo.eligible(after: t-20, now: t-1, selected: [], saved: []))
        #expect(!photo.eligible(after: nil, now: t, selected: [], saved: []))
        #expect(photo.eligible(after: nil, now: t, selected: [photo.key], saved: []))
        #expect(!photo.eligible(after: t, now: t, selected: [], saved: [photo.key]))
        let edit = SyncPhoto(id: 28, taken: t, modified: photo.modified + 1, size: 200)
        #expect(edit.key != photo.key)
        #expect(!edit.eligible(after: t+1, now: t+2000, selected: [], saved: []))
    }

    @Test func albumRoundTripAndAccountPinning() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let mount = root.appendingPathComponent("GoogleDrive-test/My Drive")
        try fm.createDirectory(at: mount, withIntermediateDirectories: true)
        let album = DriveAlbum(root: root)
        let folder = try await album.folder(for: "first", account: nil, create: true)
        let account = await album.accountKey(for: folder)
        let other = root.appendingPathComponent("GoogleDrive-other/My Drive")
        try fm.createDirectory(at: other, withIntermediateDirectories: true)
        await #expect(throws: (any Error).self) { try await album.folder(for: "first", account: nil, create: true) }
        #expect(try await album.folder(for: "first", account: account, create: true) == folder)
        let data = NSMutableData()
        let writer = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        let context = try #require(CGContext(data: nil, width: 60, height: 40, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let original = try #require(context.makeImage())
        CGImageDestinationAddImage(writer, original, nil)
        #expect(CGImageDestinationFinalize(writer))
        let item = try await album.put(data as Data, photo: photo, in: folder)
        #expect(try await album.put(data as Data, photo: photo, in: folder) == item)
        #expect(try await album.list(folder) == [item])
        #expect(try Data(contentsOf: item.url) == data as Data)
        #expect(try await album.image(item, pixels: 30).width == 30)
        #expect(try fm.contentsOfDirectory(atPath: folder.path).count == 1)
        await #expect(throws: (any Error).self) { try await album.put(Data([1,2]), photo: photo, in: folder) }
        // A provider change must not make a stale URL follow a replacement link.
        let otherFile = root.appendingPathComponent("outside.png")
        try fm.moveItem(at: item.url, to: otherFile)
        try fm.createSymbolicLink(at: item.url, withDestinationURL: otherFile)
        #expect(try await album.list(folder).isEmpty)
        await #expect(throws: (any Error).self) { try await album.image(item, pixels: 30) }
        await #expect(throws: (any Error).self) { try await album.put(data as Data, photo: photo, in: folder) }
        #expect(try Data(contentsOf: otherFile) == data as Data)
        let second = try await album.folder(for: "second", account: account, create: true)
        #expect(try await album.list(second).isEmpty)
        try fm.removeItem(at: second)
        try fm.createSymbolicLink(at: second, withDestinationURL: folder)
        await #expect(throws: (any Error).self) { try await album.list(second) }
        try fm.removeItem(at: mount)
        await #expect(throws: (any Error).self) { try await album.folder(for: "first", account: account, create: true) }
    }
}
