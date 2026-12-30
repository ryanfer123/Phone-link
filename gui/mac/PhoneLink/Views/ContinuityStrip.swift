import PhoneLinkKit
import SwiftUI

struct ContinuityStrip: View {
    @Environment(AppNavigator.self) private var navigator
    @Environment(EngineController.self) private var controller
    @Environment(DrivePhotoSync.self) private var sync
    @Environment(NotificationsModel.self) private var feed
    @Environment(MessagesModel.self) private var messages
    @Environment(CallsModel.self) private var calls
    @Environment(SettingsModel.self) private var settings
    @Environment(MacAlerts.self) private var alerts
    @Environment(ScreenMirroringModel.self) private var mirroring

    /// The phone's screen can open now.
    private var isLinked: Bool { controller.connected && !controller.allFeaturesDisabled }

    private var screenStatus: String {
        if !mirroring.isOffered { return String(localized: "Unavailable") }
        return isLinked ? String(localized: "Open on Mac") : String(localized: "Waiting for phone")
    }

    /// The phone shares its notifications, and macOS lets none of them show.
    private var blockedOnMac: Bool {
        switch feed.content {
        case .list, .empty, .syncing: alerts.allowed == false
        default: false
        }
    }

    private var notificationStatus: String {
        guard let state = feed.state else { return String(localized: "Checking…") }
        if !state.capable { return String(localized: "Unavailable") }
        if state.postNotificationNeeded || !state.devicePermission { return String(localized: "Allow on phone") }
        if !state.pcPermission { return String(localized: "Turn on") }
        if blockedOnMac { return String(localized: "Check Mac alerts") }
        if settings.pausesAllNotifications { return String(localized: "Paused") }
        if alerts.allowed == true && !alerts.banners { return String(localized: "Mac banners off") }
        if settings.defaultChoice == .off { return String(localized: "Off") }
        if settings.defaultChoice == .listOnly { return String(localized: "List only") }
        if !controller.connected { return String(localized: "Waiting for phone") }
        let waiting = DockBadge.count(of: .notifications, in: DockBadge.Sections(messages: messages, calls: calls, notifications: feed))
        return waiting > 0 ? String(localized: "\(waiting) waiting") : String(localized: "Banners enabled")
    }

    var body: some View {
        HStack(spacing: 10) {
            ContinuityAction(title: "Photos", detail: sync.summary, help: sync.issue, icon: "photo.stack.fill", color: .indigo,
                             active: sync.copying) { navigator.show(.photos) } preview: { LatestPhotos() }
            ContinuityAction(title: "Notifications", detail: notificationStatus, icon: "bell.fill", color: .orange,
                             active: feed.isRequestingAccess) {
                if blockedOnMac {
                    alerts.openSettings()
                } else {
                    navigator.show(.notifications)
                }
            } preview: {
                WaitingApps(packageNames: feed.content == .list ? OverviewActivity.waitingApps(in: feed.notifications) : [])
            }
            ContinuityAction(title: "Phone Screen",
                             detail: screenStatus,
                             icon: "macbook.and.iphone", color: .teal, active: false) {
                mirroring.openPhoneScreen()
            } preview: {
                // Only this one opens a window of its own.
                Image(systemName: "arrow.up.right").font(.callout.weight(.semibold)).foregroundStyle(.secondary)
            }
            .disabled(!mirroring.isOffered || !isLinked)
        }
        .task { await alerts.refresh() }
    }
}

/// The phone's newest photos, fanned; nothing until their thumbnails are there.
private struct LatestPhotos: View {
    @Environment(PhotosModel.self) private var photos
    @State private var pictures: [NSImage] = []

    var body: some View {
        let newest = Array(photos.items.lazy.filter(\.photo.hasThumbnail).prefix(3).map(\.id))
        HStack(spacing: -16) {
            ForEach(Array(pictures.enumerated()), id: \.offset) { index, picture in
                Image(nsImage: picture).resizable().scaledToFill()
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.white.opacity(0.85), lineWidth: 1.5) }
                    .shadow(color: .black.opacity(0.22), radius: 2, y: 1)
                    .rotationEffect(.degrees([-7, 2, 8][index % 3]))
                    .zIndex(Double(-index))
            }
        }
        .task(id: newest) {
            var loaded: [NSImage] = []
            for id in newest {
                if let picture = await photos.preview(of: id) { loaded.append(picture) }
            }
            if !Task.isCancelled { pictures = loaded }
        }
    }
}

/// The apps whose notifications wait, newest first.
private struct WaitingApps: View {
    let packageNames: [String]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(packageNames, id: \.self) { PhoneAppIcon(packageName: $0, size: 26) }
        }
    }
}

struct ContinuityAction<Preview: View>: View {
    let title: LocalizedStringKey
    let detail: String
    /// The tooltip, when it has more to say than `detail`.
    var help: String?
    let icon: String
    let color: Color
    let active: Bool
    let action: () -> Void
    @ViewBuilder let preview: Preview
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(color.gradient, in: RoundedRectangle(cornerRadius: 9))
                        .symbolEffect(.pulse, options: .repeating, isActive: active && !reduce)
                    Spacer(minLength: 0)
                    preview.accessibilityHidden(true)
                }
                .frame(height: 42)
                .padding(.bottom, 8)
                Text(title).font(.headline).lineLimit(1)
                Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(1).contentTransition(.opacity)
            }
            .padding(14)
            .background(.primary.opacity(hover ? 0.075 : 0.035), in: shape)
            .overlay { shape.strokeBorder(.primary.opacity(hover ? 0.16 : 0.08)) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help ?? detail)
        .onHover { hover = $0 }
        .scaleEffect(hover && !reduce ? 1.012 : 1)
        .animation(reduce ? nil : .smooth(duration: 0.2), value: hover)
        .animation(reduce ? nil : .easeInOut(duration: 0.22), value: detail)
    }

    private var shape: some InsettableShape { RoundedRectangle(cornerRadius: 15, style: .continuous) }
}
