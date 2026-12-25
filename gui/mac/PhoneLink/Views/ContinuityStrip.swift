import PhoneLinkKit
import SwiftUI

struct ContinuityStrip: View {
    @Environment(AppNavigator.self) private var navigator
    @Environment(EngineController.self) private var controller
    @Environment(DrivePhotoSync.self) private var sync
    @Environment(NotificationsModel.self) private var feed
    @Environment(SettingsModel.self) private var settings
    @Environment(MacAlerts.self) private var alerts
    @Environment(ScreenMirroringModel.self) private var mirroring
    @Environment(\.openSettings) private var openSettings

    private var notificationStatus: String {
        guard let state = feed.state else { return String(localized: "Checking…") }
        if !state.capable { return String(localized: "Unavailable") }
        if state.postNotificationNeeded || !state.devicePermission { return String(localized: "Allow on phone") }
        if !state.pcPermission { return String(localized: "Turn on") }
        if alerts.allowed == false || !alerts.banners { return String(localized: "Check Mac alerts") }
        if settings.pausesAllNotifications { return String(localized: "Paused") }
        if settings.defaultChoice == .off { return String(localized: "Off") }
        if settings.defaultChoice == .listOnly { return String(localized: "List only") }
        if !controller.connected { return String(localized: "Waiting for phone") }
        return String(localized: "Banners enabled")
    }

    var body: some View {
        HStack(spacing: 10) {
            ContinuityAction(title: "Photos", detail: sync.status, icon: "photo.stack.fill", color: .indigo,
                             active: sync.copying) { navigator.show(.photos) }
            ContinuityAction(title: "Notifications", detail: notificationStatus, icon: "bell.fill", color: .orange,
                             active: feed.isRequestingAccess) {
                if feed.state?.devicePermission == true && (alerts.allowed == false || !alerts.banners) {
                    alerts.openSettings()
                } else if settings.pausesAllNotifications || (settings.defaultChoice ?? .bannersAndList) != .bannersAndList {
                    UserDefaults.standard.set(SettingsPane.notifications.rawValue, forKey: PreferenceKeys.settingsPane)
                    openSettings()
                } else {
                    navigator.show(.notifications)
                }
            }
            ContinuityAction(title: "Phone Screen",
                             detail: mirroring.isOffered ? String(localized: "Open on Mac") : String(localized: "Unavailable"),
                             icon: "macbook.and.iphone", color: .teal, active: false) {
                mirroring.openPhoneScreen()
            }.disabled(!mirroring.isOffered)
        }
        .task { await alerts.refresh() }
    }
}

struct ContinuityAction: View {
    let title: LocalizedStringKey
    let detail: String
    let icon: String
    let color: Color
    let active: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(color.gradient, in: RoundedRectangle(cornerRadius: 9))
                        .symbolEffect(.pulse, options: .repeating, isActive: active && !reduce)
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.caption.bold())
                        .foregroundStyle(hover ? color : .secondary)
                        .offset(x: hover && !reduce ? 2 : 0, y: hover && !reduce ? -2 : 0)
                }
                Text(title).font(.headline).lineLimit(1)
                Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(1).contentTransition(.opacity)
            }
            .padding(13)
            .background(color.opacity(hover ? 0.13 : 0.065), in: RoundedRectangle(cornerRadius: 15))
            .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(color.opacity(hover ? 0.35 : 0.12)) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(detail)
        .onHover { hover = $0 }
        .scaleEffect(hover && !reduce ? 1.012 : 1)
        .animation(reduce ? nil : .smooth(duration: 0.2), value: hover)
        .animation(reduce ? nil : .easeInOut(duration: 0.22), value: detail)
    }
}
