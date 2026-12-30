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

    /// The names Drive for desktop gives the My Drive folder, which follow the user's language.
    static let myDriveNames = [
        "My Drive", "내 드라이브", "マイドライブ", "我的云端硬盘", "我的雲端硬碟", "Mi unidad", "Meu Drive", "O meu disco",
        "Mon Drive", "Meine Ablage", "Il mio Drive", "Mijn Drive", "Mój dysk", "Мой диск",
    ]

    /// The My Drive folder of the account mounted at `account`; `nil` when it holds none by a known name.
    static func myDrive(in account: URL) -> URL? {
        myDriveNames.lazy
            .map { account.appendingPathComponent($0, isDirectory: true) }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// What Drive for desktop offers on this Mac.
    public enum Availability: Equatable, Sendable {
        /// No account's folder: Drive was never set up here.
        case none
        /// `prepare` has a folder to use: exactly one account, whose My Drive is there.
        case ready
        /// An account's folder is there, but none `prepare` can use: several accounts, Drive closed, or
        /// a My Drive folder by a name not known here. The user can still choose one.
        case needsChoice
    }

    public static func availability(under root: URL = cloudStorage) -> Availability {
        let accounts = ((try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("GoogleDrive-") }
        guard let account = accounts.first else { return .none }
        return accounts.count == 1 && myDrive(in: account) != nil ? .ready : .needsChoice
    }

    public static func prepare(under root: URL = cloudStorage) throws -> URL {
        let fm = FileManager.default
        let accounts = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("GoogleDrive-") }
        guard accounts.count == 1 else { throw CocoaError(.fileNoSuchFile) }
        guard let drive = myDrive(in: accounts[0]) else { throw CocoaError(.fileNoSuchFile) }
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
