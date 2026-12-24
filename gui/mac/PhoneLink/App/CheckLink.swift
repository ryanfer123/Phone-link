import Foundation
import PhoneLinkEngine
import PhoneLinkKit

extension AppDelegate {
    /// Local, explicit diagnostic. Emit only state transitions, never account,
    /// phone, network or content identifiers. No background recording.
    func checkLink() async {
        var last = ""
        for tick in 0..<120 {
            let state: String
            switch controller.phase {
            case .idle, .starting: state = "starting"
            case .webSignIn, .signedOut, .accountRemoved: state = "sign-in-required"
            case .selectingPhone: state = "select-phone"
            case .failed: state = "startup-failed"
            case .running:
                let s26 = controller.phone.map { GalaxyModel.matches(name: $0.name, model: $0.model) } ?? false
                let live = controller.connected && !controller.allFeaturesDisabled && deviceStatus.summary != nil
                let battery = deviceStatus.summary?.batteryPercent.map { String($0) } ?? "unknown"
                state = "s26=\(s26) connected=\(controller.connected) live=\(live) battery=\(battery) disabled=\(controller.allFeaturesDisabled) failed=\(controller.connectFailure != nil)"
            }
            if state != last || tick == 119 {
                FileHandle.standardOutput.write(Data("link-check \(tick)s \(state)\n".utf8))
                last = state
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }
}
