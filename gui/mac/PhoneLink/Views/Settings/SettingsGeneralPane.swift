import PhoneLinkKit
import ServiceManagement
import SwiftUI

private let log = AppLog(category: "settings")

/// General: how Phone Link opens and looks, what the selected phone shares with this Mac, and updates.
struct SettingsGeneralPane: View {
    @Environment(SettingsModel.self) private var model
    @Environment(EngineController.self) private var controller
    @Environment(WallpaperModel.self) private var wallpaper
    @Environment(GlobalHotKey.self) private var hotKey
    @AppStorage(PreferenceKeys.showMenuBarExtra) private var showMenuBarExtra = true
    @AppStorage(PreferenceKeys.showWindowAtLaunch) private var showWindowAtLaunch = true
    @AppStorage(PreferenceKeys.showsLiveActivities) private var showsLiveActivities = true
    /// The login item's state as macOS reports it; read when the pane appears and when the app becomes
    /// active (the user changes it in System Settings).
    @State private var loginItem: SMAppService.Status?
    @State private var loginItemFailure: String?

    var body: some View {
        @Bindable var model = model
        @Bindable var wallpaper = wallpaper
        Form {
            Section {
                Toggle(isOn: opensAtLogin) {
                    Text("Open Phone Link at login")
                    if loginItem == .requiresApproval {
                        Text("Allow Phone Link in System Settings › General › Login Items.")
                    }
                }
                if loginItem == .requiresApproval {
                    Button("Open Login Items Settings") {
                        SMAppService.openSystemSettingsLoginItems()
                    }
                }
                Toggle("Open the Phone Link window at launch", isOn: $showWindowAtLaunch)
                Toggle("Show Phone Link in the menu bar", isOn: $showMenuBarExtra)
                if #available(macOS 27.3, *) {
                    Toggle(isOn: $showsLiveActivities) {
                        Text("Show Live Activities in the menu bar")
                        Text("Matches, file transfers, music and charging. They start while a Phone Link window is open.")
                    }
                }
                Toggle(isOn: Binding(get: { hotKey.isEnabled }, set: { hotKey.setEnabled($0) })) {
                    Text("Open Quick Find from any app with ⌃⌘K")
                    if hotKey.failed {
                        Text("Another app uses this shortcut.")
                    } else {
                        Text("In Phone Link, press ⌘K.")
                    }
                }
                Toggle(isOn: $wallpaper.usesAsBackground) {
                    Text("Use phone wallpaper as sidebar background")
                    if wallpaper.transparencyReduced {
                        Text("Shown when Reduce Transparency is off in System Settings › Accessibility › Display.")
                    }
                }
            }
            Section {
                Toggle(isOn: $model.sharesClipboard) {
                    Text("Share clipboard")
                    if model.clipboardState?.capable == false {
                        Text("This phone doesn't support clipboard sharing.")
                    } else if model.clipboardState?.applicable == false {
                        Text("Clipboard sharing is turned off on this Mac.")
                    } else {
                        Text("Copy text and images on one device and paste them on the other.")
                    }
                }
                .disabled(!model.clipboardToggleApplies)
                SettingsRemoteControlRow()
                SettingsMediaControlsRows()
            } header: {
                Text(controller.phone?.name ?? String(localized: "Phone"))
            } footer: {
                if !model.isAvailable {
                    Text("Settings are available once Phone Link is connected.")
                }
            }
            SettingsUpdatesSection()
        }
        .settingsPaneForm()
        .onAppear {
            loginItem = SMAppService.mainApp.status
            model.reload()
        }
        // Back from approving the login item in System Settings.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            loginItem = SMAppService.mainApp.status
        }
        .alert(loginItemFailure ?? "", isPresented: loginItemFailurePresented) {
        } message: {
            Text("You can change this in System Settings › General › Login Items.")
        }
    }

    private var opensAtLogin: Binding<Bool> {
        Binding(
            get: { loginItem == .enabled || loginItem == .requiresApproval },
            set: { open in
                do {
                    if open {
                        try SMAppService.mainApp.register()
                    } else {
                        try SMAppService.mainApp.unregister()
                    }
                } catch {
                    log.error("login item not \(open ? "added" : "removed", privacy: .public): \(error: error)")
                    loginItemFailure = open
                        ? String(localized: "Phone Link Couldn't Be Added to Login Items")
                        : String(localized: "Phone Link Couldn't Be Removed from Login Items")
                }
                loginItem = SMAppService.mainApp.status
            }
        )
    }

    private var loginItemFailurePresented: Binding<Bool> {
        Binding(get: { loginItemFailure != nil }, set: { if !$0 { loginItemFailure = nil } })
    }
}
