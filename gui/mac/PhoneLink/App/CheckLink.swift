import Foundation
import PhoneLinkEngine
import PhoneLinkKit

extension AppDelegate {
    /// Local, explicit diagnostic. Emit only state transitions, never account,
    /// phone, network or content identifiers. Does not modify permissions or sync settings.
    func checkLink() async {
        var last = ""
        let start = Int64(Date().timeIntervalSince1970 * 1000)
        var incoming = false
        var checkMac = CommandLine.arguments.contains("--test-mac-alert")
        let duration = 600
        for tick in 0..<duration {
            let state: String
            switch controller.phase {
            case .idle, .starting: state = "starting"
            case .webSignIn, .signedOut, .accountRemoved: state = "sign-in-required"
            case .selectingPhone: state = "select-phone"
            case .failed: state = "startup-failed"
            case .running:
                let galaxy = controller.phone.map { GalaxyModel.matches(name: $0.name, model: $0.model) } ?? false
                let live = controller.connected && !controller.allFeaturesDisabled && deviceStatus.summary != nil
                let battery = deviceStatus.summary?.batteryPercent.map { String($0) } ?? "unknown"
                if tick.isMultiple(of: 5) {
                    await macAlerts.refresh()
                    await macAlerts.observeDelivery()
                    if checkMac && macAlerts.allowed == true {
                        checkMac = false
                        Task { await macAlerts.test() }
                    }
                }
                if notifications.notifications.contains(where: { $0.timeMs >= start }) { incoming = true }
                let alert = notifications.state
                let features = [
                    "incoming": incoming, "phoneDelivered": macAlerts.phoneDelivery,
                    "macAllowed": macAlerts.allowed == true, "banners": macAlerts.banners,
                    "macTest": macAlerts.testDelivered == true, "phoneAccess": alert?.devicePermission == true,
                    "needsPost": alert?.postNotificationNeeded == true, "listener": alert?.capable == true,
                    "feedOn": alert?.pcPermission == true, "notifSync": (alert?.lastUpdatedMs ?? 0) >= start,
                    "defaultBanners": (settings.defaultChoice ?? .bannersAndList) == .bannersAndList, "muted": settings.pausesAllNotifications,
                    "cloudOn": photoSync.enabled, "albumReady": photoSync.folder != nil,
                    "cloudIssue": photoSync.issue != nil, "hasCloudPhotos": !photoSync.items.isEmpty,
                    "clipboard": settings.sharesClipboard,
                    "notifications": !notifications.notifications.isEmpty, "messages": !messages.conversations.isEmpty,
                    "photos": !photos.items.isEmpty, "contacts": !contacts.contacts.isEmpty,
                    "history": !calls.calls.isEmpty, "apps": !phoneApps.apps.isEmpty,
                    "sendOffered": fileTransfer.canSend, "finderEnabled": phoneFiles.enabled,
                    "mirroringOffered": mirroring.isOffered, "drive": fileTransfer.usesGoogleDrive
                ]
                let flags = features.keys.sorted().map { "\($0)=\(features[$0] == true)" }.joined(separator: " ")
                state = "galaxy=\(galaxy) connected=\(controller.connected) live=\(live) battery=\(battery) disabled=\(controller.allFeaturesDisabled) failed=\(controller.connectFailure != nil) \(flags)"
            }
            if state != last || tick == duration - 1 {
                FileHandle.standardOutput.write(Data("link-check \(tick)s \(state)\n".utf8))
                last = state
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }
}
