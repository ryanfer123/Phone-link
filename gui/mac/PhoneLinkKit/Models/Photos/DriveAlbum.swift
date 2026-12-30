import CryptoKit
import Foundation
import Darwin
import ImageIO

/// A photo version is unique to the phone, capture, and edit. The file name
/// contains no device identifier or original (potentially private) path.
public struct SyncPhoto: Hashable, Sendable {
    public let id: Int64
    public let taken: Int64
    public let modified: Int64
    public let size: Int64

    public var key: String { Self.digest("\(id):\(taken):\(modified):\(size)") }

    static func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    func eligible(after start: Int64?, now: Int64, selected: Set<String>, saved: Set<String>) -> Bool {
        if selected.contains(key) { return true }
        guard let start, taken > 0, taken >= start, taken <= now else { return false }
        return !saved.contains(key)
    }
}

public struct DrivePhoto: Identifiable, Equatable, Sendable {
    public let url: URL
    public let date: Date
    public var id: String { url.lastPathComponent }
    /// The phone gave the photo no date when it reads as 1970.
    public var knownDate: Date? { date.timeIntervalSince1970 > 0 ? date : nil }
    /// When it was taken, which is all the album knows of a photo: its file name means nothing to a user.
    public var title: String {
        knownDate?.formatted(.dateTime.year().month().day().hour().minute()) ?? String(localized: "No Date")
    }
    var key: String { String(url.deletingPathExtension().lastPathComponent.suffix(32)) }
}

/// Why the album in Google Drive can't be used.
public enum DriveAlbumError: LocalizedError, Equatable {
    /// No Google Drive folder on this Mac: Drive for desktop is missing, closed or signed out.
    case driveNotFound
    /// Drive runs, but its account holds no My Drive folder by a name known here.
    case myDriveNotFound
    /// Several Drive accounts, and none was used before.
    case severalAccounts
    /// The Drive account the album was made in is no longer on this Mac, though another one is.
    case accountMissing
    /// The album's folder can't be created, or not written to.
    case notWritable
    /// The album has no folder yet, and none was to be created.
    case noAlbum

    public var errorDescription: String? {
        switch self {
        case .driveNotFound:
            String(localized: "Open Google Drive for desktop and sign in, then try again.")
        case .myDriveNotFound:
            String(localized: "Phone Link can't find the My Drive folder of your Google Drive. Check in the Finder that it's there, then try again.")
        case .severalAccounts:
            String(localized: "This Mac has more than one Google Drive account. Leave one signed in to Google Drive for desktop, then try again.")
        case .accountMissing:
            String(localized: "The Google Drive account with your photos isn't on this Mac. Sign in to it in Google Drive for desktop, then try again.")
        case .notWritable:
            String(localized: "Phone Link can't save to My Drive › Phone Link. Check that the folder isn't read-only, then try again.")
        case .noAlbum:
            String(localized: "No photos in Google Drive yet.")
        }
    }
}

/// A bounded, serial I/O lane for Drive for desktop. No local Photos import,
/// Quick Look file or thumbnail cache. File Provider may cache streamed data.
public actor DriveAlbum {
    // Accept only camera and screenshot formats ImageIO can identify.
    private static let extensions = [
        "public.jpeg": "jpg", "public.png": "png", "public.heic": "heic",
        "public.heif": "heif", "public.webp": "webp", "public.avif": "avif",
        "com.compuserve.gif": "gif", "public.tiff": "tiff", "com.microsoft.bmp": "bmp"
    ]
    private let root: URL
    public init(root: URL = GoogleDriveDestination.cloudStorage) { self.root = root }

    private func check(_ url: URL, directory: Bool) throws {
        var fresh = url
        fresh.removeAllCachedResourceValues()
        let v = try fresh.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey])
        guard v.isSymbolicLink != true, (directory ? v.isDirectory : v.isRegularFile) == true else {
            throw CocoaError(.fileReadNoPermission)
        }
    }

    /// Pin the chosen Drive account. Never switch silently to a different
    /// mounted account, and never recreate a missing provider mount.
    func folder(for device: String, account: String?, create: Bool) throws -> URL {
        let fm = FileManager.default
        // No CloudStorage folder either means no provider was ever set up.
        let mounts = ((try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("GoogleDrive-") }
        guard !mounts.isEmpty else { throw DriveAlbumError.driveNotFound }
        let candidates = mounts.filter { account == nil || SyncPhoto.digest($0.lastPathComponent) == account }
        guard let mount = candidates.first else { throw DriveAlbumError.accountMissing }
        guard candidates.count == 1 else { throw DriveAlbumError.severalAccounts }
        try check(mount, directory: true)
        guard var folder = GoogleDriveDestination.myDrive(in: mount) else {
            // Drive removes its folders while it is closed, and leaves the account's, empty.
            let others = (try? fm.contentsOfDirectory(at: mount, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
            throw others.isEmpty ? DriveAlbumError.driveNotFound : .myDriveNotFound
        }
        try check(folder, directory: true)
        for segment in ["Phone Link", "Photos", "Phone-" + String(device.prefix(12))] {
            folder.appendPathComponent(segment, isDirectory: true)
            if !fm.fileExists(atPath: folder.path) {
                guard create else { throw DriveAlbumError.noAlbum }
                do {
                    try fm.createDirectory(at: folder, withIntermediateDirectories: false)
                } catch {
                    throw DriveAlbumError.notWritable
                }
            }
            try check(folder, directory: true)
        }
        guard !create || fm.isWritableFile(atPath: folder.path) else { throw DriveAlbumError.notWritable }
        return folder
    }

    func accountKey(for folder: URL) -> String {
        var mount = folder
        for _ in 0..<4 { mount.deleteLastPathComponent() }
        return SyncPhoto.digest(mount.lastPathComponent)
    }

    func list(_ folder: URL) throws -> [DrivePhoto] {
        try validate(folder)
        let files = try FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey], options: .skipsHiddenFiles)
        return files.compactMap { url -> DrivePhoto? in
            let fields = url.deletingPathExtension().lastPathComponent.split(separator: "_")
            guard fields.count == 2, let ms = Int64(fields[0]), fields[1].count == 32,
                  fields[1].allSatisfy({ $0.isHexDigit }),
                  Self.extensions.values.contains(url.pathExtension),
                  (try? check(url, directory: false)) != nil else { return nil }
            return DrivePhoto(url: url, date: Date(timeIntervalSince1970: Double(ms) / 1000))
        }.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date > $1.date }
    }

    private func validate(_ folder: URL) throws {
        var current = root
        let components = folder.standardizedFileURL.pathComponents
        let base = root.standardizedFileURL.pathComponents
        guard components.starts(with: base), components.count == base.count + 5,
              components[base.count].hasPrefix("GoogleDrive-"),
              GoogleDriveDestination.myDriveNames.contains(components[base.count + 1]),
              Array(components.suffix(3).prefix(2)) == ["Phone Link", "Photos"],
              components.last?.hasPrefix("Phone-") == true else { throw CocoaError(.fileReadNoPermission) }
        for segment in components.dropFirst(base.count) {
            current.appendPathComponent(segment, isDirectory: true)
            try check(current, directory: true)
        }
    }

    private static let byteLimit = 128 * 1024 * 1024

    // Keep file operations anchored to the verified directory across renames.
    private func openAlbum(_ folder: URL) throws -> Int32 {
        try validate(folder)
        let fd = Darwin.open(folder.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard fd >= 0 else { throw CocoaError(.fileReadNoPermission) }
        return fd
    }

    private func source(for bytes: Data) throws -> (CGImageSource, String) {
        guard !bytes.isEmpty, bytes.count <= Self.byteLimit,
              let source = CGImageSourceCreateWithData(bytes as CFData, nil),
              CGImageSourceGetStatus(source) == .statusComplete,
              let type = CGImageSourceGetType(source) as String?,
              let ext = Self.extensions[type], CGImageSourceGetCount(source) > 0,
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int,
              let height = info[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= 220_000_000 / height
        else { throw CocoaError(.fileReadCorruptFile) }
        return (source, ext)
    }

    func put(_ bytes: Data, photo: SyncPhoto, in folder: URL) throws -> DrivePhoto {
        try Task.checkCancellation()
        let dir = try openAlbum(folder)
        defer { Darwin.close(dir) }
        let (_, ext) = try source(for: bytes)
        let time = photo.taken > 0 ? photo.taken : photo.modified
        let name = "\(time)_\(photo.key).\(ext)"
        let url = folder.appendingPathComponent(name)
        if !FileManager.default.fileExists(atPath: url.path) {
            let temp = ".\(UUID().uuidString).partial"
            let fd = openat(dir, temp, O_CREAT | O_EXCL | O_WRONLY | O_NOFOLLOW | O_CLOEXEC, 0o600)
            guard fd >= 0 else { throw DriveAlbumError.notWritable }
            defer { unlinkat(dir, temp, 0) }
            let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            try handle.write(contentsOf: bytes)
            try handle.close()
            try Task.checkCancellation()
            guard renameatx_np(dir, temp, dir, name, UInt32(RENAME_EXCL)) == 0 else {
                throw CocoaError(.fileWriteUnknown)
            }
        }
        try check(url, directory: false)
        return DrivePhoto(url: url, date: Date(timeIntervalSince1970: Double(time) / 1000))
    }

    public func image(_ item: DrivePhoto, pixels: Int) throws -> CGImage {
        try Task.checkCancellation()
        let dir = try openAlbum(item.url.deletingLastPathComponent())
        defer { Darwin.close(dir) }
        let fd = openat(dir, item.url.lastPathComponent, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw CocoaError(.fileReadNoPermission) }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
              info.st_size > 0, info.st_size <= Self.byteLimit,
              let data = try handle.read(upToCount: Self.byteLimit + 1), data.count == info.st_size
        else { throw CocoaError(.fileReadCorruptFile) }
        let (source, ext) = try source(for: data)
        try Task.checkCancellation()
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: min(4096, max(1, pixels)),
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard ext == item.url.pathExtension,
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return image
    }
}
