import PhoneLinkKit
import SwiftUI

struct AlertDeliverySection: View {
    @Environment(MacAlerts.self) private var system
    @Environment(SettingsModel.self) private var settings
    @Environment(NotificationsModel.self) private var feed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: system.phoneDelivery ? "bell.badge.fill" : "bell")
                        .foregroundStyle(system.phoneDelivery ? Color.teal : .secondary)
                        .accessibilityHidden(true)
                    Text(system.phoneDelivery ? "Phone alert received this session" : "No phone alert confirmed this session")
                        .font(.headline)
                    Spacer()
                    Button {
                        Task { await checkDelivery() }
                    } label: {
                        Label("Check Now", systemImage: "arrow.clockwise")
                    }
                    .controlSize(.small)
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: system.phoneDelivery)
                Divider()
                Grid(horizontalSpacing: 12, verticalSpacing: 10) {
                    GridRow {
                        check("Link to Windows access", icon: "iphone", enabled: feed.state.map {
                            $0.capable && $0.devicePermission && !$0.postNotificationNeeded
                        })
                        check("Show on this Mac", icon: "desktopcomputer", enabled: feed.state?.pcPermission)
                    }
                    GridRow {
                        check("macOS banners", icon: "rectangle.topthird.inset.filled",
                              enabled: system.allowed.map { $0 && system.banners })
                        check("Default app banners", icon: "square.grid.2x2", enabled: settings.notificationsState.map { _ in
                            (settings.defaultChoice ?? .bannersAndList) == .bannersAndList && !settings.pausesAllNotifications
                        })
                    }
                }
            }
            .padding(.vertical, 4)
            HStack {
                Button("Mac Settings") { system.openSettings() }
                Spacer()
                if system.testing {
                    ProgressView().controlSize(.small).accessibilityLabel("Checking…")
                } else if let delivered = system.testDelivered {
                    Label(delivered ? "Mac test delivered" : "Delivery not confirmed",
                          systemImage: delivered ? "checkmark.circle" : "exclamationmark.triangle")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Button("Test Mac Alert") { Task { await system.test() } }
                    .disabled(system.testing || system.allowed != true)
            }
        } header: {
            Text("Delivery checks")
        } footer: {
            Text("A test alert checks this Mac only. For a phone test, leave Phone Link running in the background and receive a new alert from an unmuted app. Focus can silence banners.")
        }
        .task(id: phase) { await checkDelivery() }
    }

    // Permission flags and Mac-only tests cannot establish phone delivery.
    private func checkDelivery() async {
        await system.refresh()
        await system.observeDelivery()
    }

    private func check(_ title: LocalizedStringKey, icon: String, enabled: Bool?) -> some View {
        let status: LocalizedStringKey = enabled == nil ? "Checking…" : enabled == true ? "On" : "Off"
        let color: Color = enabled == nil ? .secondary : enabled == true ? .teal : .orange
        return HStack(spacing: 6) {
            Image(systemName: icon)
                .frame(width: 17)
                .foregroundStyle(.secondary)
            Text(title)
            Spacer(minLength: 4)
            Image(systemName: enabled == nil ? "circle.dashed" : enabled == true ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(color)
            Text(status).font(.callout.weight(.medium))
        }
        .padding(.trailing, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(status))
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: enabled)
    }
}
