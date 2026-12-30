import PhoneLinkKit
import SwiftUI

/// The app: a menu bar extra (the phone's status and quick controls), a Settings window, and the
/// main and sign-in windows the app delegate opens on demand.
@main
struct PhoneLinkApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var app
    @AppStorage(PreferenceKeys.showMenuBarExtra) private var showMenuBarExtra = true

    var body: some Scene {
        MenuBarExtra(isInserted: $showMenuBarExtra) {
            app.environments(PhoneMenu(quickFind: app.toggleQuickFind))
        } label: {
            Label("Phone Link", image: "MenuBarIcon")
        }
        .menuBarExtraStyle(.menu)

        Settings {
            app.environments(SettingsView())
        }
        .commands {
            PhoneCommands(app: app)
        }
    }
}

/// The app's own menu in the main menu bar: what the menu bar extra offers, so nothing depends on
/// the extra being shown (HIG › The menu bar › Menu bar extras).
struct PhoneCommands: Commands {
    let app: AppDelegate

    var body: some Commands {
        // Use the same edition information and license links as the menu bar extra.
        CommandGroup(replacing: .appInfo) {
            Button("About Phone Link") { AboutPanel.show() }
        }
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") { app.updates.checkNow() }
                .disabled(!app.updates.isEnabled)
        }
        CommandGroup(after: .windowArrangement) {
            Button("Phone Link Window") { app.showMainWindow() }
                .keyboardShortcut("0", modifiers: .command)
        }
        CommandMenu("Phone") {
            if app.controller.phase == .running {
                Button("Quick Find…") { app.toggleQuickFind() }.keyboardShortcut("k")
                Button("New Message") { app.startNewMessage() }
                    .keyboardShortcut("n")
                    .disabled(app.messages.isGated || app.controller.phone == nil)
                Divider()
                Button("Overview") { app.navigator.show(.overview) }.keyboardShortcut("1")
                Button("Notifications") { app.navigator.show(.notifications) }.keyboardShortcut("2")
                Button("Messages") { app.navigator.show(.messages) }.keyboardShortcut("3")
                Button("Photos") { app.navigator.show(.photos) }.keyboardShortcut("4")
                if app.isListed(.calls) {
                    Button("Calls") { app.navigator.show(.calls) }.keyboardShortcut("5")
                }
                if app.isListed(.contacts) {
                    Button("Contacts") { app.navigator.show(.contacts) }.keyboardShortcut("6")
                }
                if app.isListed(.apps) {
                    Button("Apps") { app.navigator.show(.apps) }.keyboardShortcut("7")
                }
                Divider()
            }
            // As in the menu bar extra: the controls only while the engine runs with a linked phone.
            if app.controller.phase == .running {
                let controls = PhoneControlGroups(
                    deviceStatus: app.deviceStatus,
                    hotspot: app.hotspot,
                    files: app.fileTransfer,
                    navigator: app.navigator,
                    mirroring: app.mirroring,
                    media: app.mediaControls,
                    separatesFirstGroup: false
                )
                controls
                if controls.showsAnything {
                    Divider()
                }
            }
            Button("Reconnect") { app.controller.refresh() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
        }
    }
}
