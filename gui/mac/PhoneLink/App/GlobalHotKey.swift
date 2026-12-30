import Carbon.HIToolbox
import Observation
import PhoneLinkKit

private let log = AppLog(category: "app")

/// The optional shortcut that opens Quick Find from any app, ⌃⌘K. Carbon's hot keys need no
/// Accessibility or Input Monitoring permission, and see no other key.
@MainActor
@Observable
final class GlobalHotKey {
    private(set) var isEnabled = false
    /// macOS refused the shortcut the last time it was turned on.
    private(set) var failed = false

    @ObservationIgnored var action: () -> Void = {}
    @ObservationIgnored private var hotKey: EventHotKeyRef?
    @ObservationIgnored private var handler: EventHandlerRef?

    /// Turns it on when the user left it on. A refusal now keeps their choice for the next launch.
    func restore() {
        if UserDefaults.standard.bool(forKey: PreferenceKeys.quickFindHotKey) { apply(true) }
    }

    func setEnabled(_ on: Bool) {
        apply(on)
        UserDefaults.standard.set(isEnabled, forKey: PreferenceKeys.quickFindHotKey)
    }

    private func apply(_ on: Bool) {
        if on {
            isEnabled = register()
            failed = !isEnabled
        } else {
            unregister()
            isEnabled = false
            failed = false
        }
    }

    private func register() -> Bool {
        guard hotKey == nil else { return true }
        if handler == nil {
            var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            // The app delegate keeps this object for the app's life, so the handler's pointer stays valid.
            let status = InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
                guard let context else { return OSStatus(eventNotHandledErr) }
                let address = UInt(bitPattern: context)
                // Carbon calls its handlers on the main thread.
                MainActor.assumeIsolated {
                    guard let pointer = UnsafeRawPointer(bitPattern: address) else { return }
                    Unmanaged<GlobalHotKey>.fromOpaque(pointer).takeUnretainedValue().action()
                }
                return noErr
            }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), &handler)
            guard status == noErr else {
                log.error("Quick Find shortcut handler not installed: \(status)")
                return false
            }
        }

        let id = EventHotKeyID(signature: 0x504C_5146, id: 1) // "PLQF"
        let status = RegisterEventHotKey(UInt32(kVK_ANSI_K), UInt32(cmdKey | controlKey), id, GetApplicationEventTarget(), 0, &hotKey)
        if status != noErr {
            log.error("Quick Find shortcut not registered: \(status)")
            hotKey = nil
        }
        return status == noErr
    }

    private func unregister() {
        guard let hotKey else { return }
        UnregisterEventHotKey(hotKey)
        self.hotKey = nil
    }
}
