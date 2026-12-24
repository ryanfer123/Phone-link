import Foundation

/// Uses Finder's Drive for desktop mount. Never guess which account should
/// receive a file, and never manufacture a missing mount or My Drive folder.
public enum GoogleDriveDestination {
    public static var cloudStorage: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/CloudStorage", isDirectory: true)
    }

    public static func isDriveFolder(_ folder: URL?, under root: URL = cloudStorage) -> Bool {
        guard let folder else { return false }
        let path = folder.standardizedFileURL.pathComponents
        let base = root.standardizedFileURL.pathComponents
        return path.count > base.count && path.starts(with: base) && path[base.count].hasPrefix("GoogleDrive-")
    }

    public static func prepare(under root: URL = cloudStorage) throws -> URL {
        let fm = FileManager.default
        let accounts = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("GoogleDrive-") }
        guard accounts.count == 1 else { throw CocoaError(.fileNoSuchFile) }
        let drive = accounts[0].appendingPathComponent("My Drive", isDirectory: true)
        let destination = drive.appendingPathComponent("Phone Link", isDirectory: true)
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey]
        for directory in [accounts[0], drive] {
            let values = try directory.resourceValues(forKeys: keys)
            guard values.isDirectory == true, values.isSymbolicLink != true else {
                throw CocoaError(.fileReadNoPermission)
            }
        }
        if !fm.fileExists(atPath: destination.path) {
            try fm.createDirectory(at: destination, withIntermediateDirectories: false)
        }
        let values = try destination.resourceValues(forKeys: keys)
        guard values.isDirectory == true, values.isSymbolicLink != true,
              fm.isWritableFile(atPath: destination.path) else { throw CocoaError(.fileWriteNoPermission) }
        return destination
    }
}

extension FileTransferModel {
    public var usesGoogleDrive: Bool { GoogleDriveDestination.isDriveFolder(receivedFilesFolder) }

    public func useGoogleDrive() {
        guard settings != nil else { return }
        do {
            changeReceivedFilesFolder(to: try GoogleDriveDestination.prepare())
        } catch {
            failure = SettingsFailure(title: String(localized: "Choose a Google Drive folder"),
                message: String(localized: "Open Google Drive for desktop, then use Change to select a folder in My Drive."))
        }
    }
}
