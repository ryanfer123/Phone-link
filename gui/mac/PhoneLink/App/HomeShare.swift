import Foundation
import Observation

@MainActor @Observable
final class HomeShare {
    struct Details: Decodable, Sendable {
        let address: String
        let port: Int
        let password: String
        let fingerprint: String

        enum CodingKeys: String, CodingKey {
            case address = "Address", port = "Port", password = "Password", fingerprint = "Fingerprint"
        }
    }

    private var child: Process?
    private var lifetime: Pipe?
    private(set) var details: Details?
    private(set) var failed = false
    private(set) var expiry = Date()
    var running: Bool { child != nil }

    func start() {
        guard !running else { return }
        failed = false
        let task = Process()
        let input = Pipe()
        let output = Pipe()
        task.executableURL = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/PhoneLinkHome")
        task.environment = ["HOME": FileManager.default.homeDirectoryForCurrentUser.path]
        task.standardInput = input
        task.standardOutput = output
        task.standardError = FileHandle.nullDevice
        task.terminationHandler = { [weak self] process in
            Task { @MainActor in
                guard let self, self.child === process else { return }
                self.failed = self.details == nil || process.terminationStatus != 0
                self.stop()
            }
        }
        do {
            try task.run()
            lifetime = input
            child = task
            expiry = Date().addingTimeInterval(900)
            Task {
                let data = await Task.detached { output.fileHandleForReading.readDataToEndOfFile() }.value
                guard child === task else { return }
                guard let value = try? JSONDecoder().decode(Details.self, from: data) else {
                    failed = true
                    stop()
                    return
                }
                details = value
            }
        } catch {
            failed = true
        }
    }

    func stop() {
        let task = child
        child = nil
        try? lifetime?.fileHandleForWriting.close()
        lifetime = nil
        details = nil
        if let task, task.isRunning { task.terminate() }
    }
}
