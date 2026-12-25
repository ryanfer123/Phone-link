import AppKit
import SwiftUI

/// Both menus share one on-demand window. Keeping it out of the app's scene list
/// avoids presenting a window when Phone Link starts in the menu bar at login.
@MainActor
enum AboutPanel {
    private static let window: NSWindow = {
        let window = NSWindow(contentViewController: NSHostingController(rootView: AboutView()))
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.title = String(localized: "About Phone Link")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.center()
        return window
    }()

    static func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}
