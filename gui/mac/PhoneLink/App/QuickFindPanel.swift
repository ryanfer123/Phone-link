import AppKit
import PhoneLinkKit
import SwiftUI

/// Quick Find's panel: opened with ⌘K, from the menus, or from any app with the optional shortcut. It
/// floats over the app in front without activating Phone Link, and closes when it loses the keyboard.
@MainActor
final class QuickFindController {
    let model = QuickFindModel()
    private let makeView: () -> AnyView
    private var panel: QuickFindPanel?

    init(makeView: @escaping () -> AnyView) {
        self.makeView = makeView
        model.close = { [weak self] in self?.close() }
    }

    func toggle() {
        if panel?.isVisible == true {
            close()
        } else {
            open()
        }
    }

    private func open() {
        let panel = panel ?? makePanel()
        self.panel = panel
        model.open()
        // Built again for each opening, so the field takes the focus and the list starts at its top.
        panel.contentViewController = NSHostingController(rootView: makeView())
        panel.setContentSize(QuickFindView.size)
        place(panel)
        panel.makeKeyAndOrderFront(nil)
    }

    private func close() {
        // Ordering out resigns key, which asks to close again.
        guard let panel, panel.isVisible else { return }
        panel.orderOut(nil)
        panel.contentViewController = nil
        model.closed()
    }

    private func makePanel() -> QuickFindPanel {
        let panel = QuickFindPanel(
            contentRect: NSRect(origin: .zero, size: QuickFindView.size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.title = String(localized: "Quick Find")
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .utilityWindow
        panel.onKey = { [weak self] key in self?.handle(key) }
        panel.onResignKey = { [weak self] in self?.close() }
        return panel
    }

    private func handle(_ key: QuickFindPanel.Key) {
        switch key {
        case .up: model.moveSelection(by: -1)
        case .down: model.moveSelection(by: 1)
        case .open: model.activateSelection()
        case .close: close()
        }
    }

    /// Centred on the screen in use, its top a fifth of the way down.
    private func place(_ panel: NSPanel) {
        guard let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }
        let size = QuickFindView.size
        let top = visible.maxY - visible.height * 0.2
        panel.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2, y: max(top - size.height, visible.minY)))
    }
}

/// A borderless panel that takes the keyboard, and takes the keys that drive the list before the
/// search field sees them.
final class QuickFindPanel: NSPanel {
    enum Key { case up, down, open, close }

    var onKey: (Key) -> Void = { _ in }
    var onResignKey: () -> Void = {}

    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, let key = key(for: event) {
            onKey(key)
        } else {
            super.sendEvent(event)
        }
    }

    override func resignKey() {
        super.resignKey()
        onResignKey()
    }

    private func key(for event: NSEvent) -> Key? {
        // While an input method composes (Korean, Japanese), these keys belong to it.
        if let editor = firstResponder as? NSTextView, editor.hasMarkedText() { return nil }
        guard event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift]) else { return nil }
        return switch event.specialKey {
        case .upArrow: .up
        case .downArrow: .down
        case .carriageReturn, .enter: .open
        default: event.keyCode == 53 ? .close : nil
        }
    }
}
