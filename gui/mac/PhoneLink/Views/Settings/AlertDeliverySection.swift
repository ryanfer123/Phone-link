import PhoneLinkKit
import SwiftUI

/// Whether the phone's alerts can reach this Mac: one line that says so, what is off and where to turn
/// it on, and every check for whoever opens it.
struct AlertDeliverySection: View {
    @Environment(MacAlerts.self) private var system
    @Environment(SettingsModel.self) private var settings
    @Environment(NotificationsModel.self) private var feed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase

    private struct Check: Identifiable {
        let id: Int
        let title: LocalizedStringKey
        /// `nil` until it is known.
        let passed: Bool?
        /// Where to turn it on.
        let help: LocalizedStringKey
    }

    private var checks: [Check] {
        [
            Check(id: 0, title: "Link to Windows access", passed: feed.state.map {
                $0.capable && $0.devicePermission && !$0.postNotificationNeeded
            }, help: "Allow notification access for Link to Windows on your phone."),
            Check(id: 1, title: "Show on this Mac", passed: feed.state?.pcPermission,
                  help: "Turn on Show notifications from my phone."),
            Check(id: 2, title: "macOS banners", passed: system.allowed.map { $0 && system.banners },
                  help: "Choose Mac Settings, then allow notifications and choose an alert style."),
            Check(id: 3, title: "Default app banners", passed: settings.notificationsState.map { _ in
                (settings.defaultChoice ?? .bannersAndList) == .bannersAndList
            }, help: "Under Apps, set Default for Apps to Banners and List."),
        ]
    }

    var body: some View {
        let checks = checks
        let off = checks.filter { $0.passed == false }
        let waiting = checks.contains { $0.passed == nil }
        Section {
            summary(off: off.count, waiting: waiting)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: system.phoneDelivery)
            ForEach(off) { check in
                LabeledContent {
                    if check.id == 2 {
                        Button("Mac Settings") { system.openSettings() }
                    }
                } label: {
                    Text(check.title)
                    Text(check.help)
                }
            }
            SettingsDisclosure(title: "Details") {
                ForEach(checks) { row($0) }
                LabeledContent {
                    HStack {
                        if system.testing {
                            ProgressView().controlSize(.small).accessibilityLabel("Checking…")
                        }
                        Button("Test Mac Alert") { Task { await system.test() } }
                            .disabled(system.testing || system.allowed != true)
                        Button("Mac Settings") { system.openSettings() }
                    }
                } label: {
                    if let delivered = system.testDelivered, !system.testing {
                        Text(delivered ? "Mac test delivered" : "Delivery not confirmed")
                    } else {
                        Text("Test this Mac")
                    }
                }
                Text("A test alert checks this Mac only. For a phone test, leave Phone Link running in the background and receive a new alert from an unmuted app. Focus can silence banners.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Delivery checks")
        }
        // Follows what the user changes on the phone, in System Settings and in this pane.
        .task(id: phase) {
            while !Task.isCancelled {
                await system.refresh()
                await system.observeDelivery()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    // Permission flags and Mac-only tests cannot establish phone delivery: the line under the title says
    // whether a phone alert was seen.
    private func summary(off: Int, waiting: Bool) -> some View {
        let symbol = off > 0 ? "exclamationmark.triangle.fill" : waiting ? "bell.fill" : "checkmark.circle.fill"
        let color: Color = off > 0 ? .orange : waiting ? .secondary : .green
        return HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(color)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Group {
                    if off > 0 {
                        Text("Some alerts may not appear")
                    } else if waiting {
                        Text("Checking…")
                    } else {
                        Text("Ready for alerts")
                    }
                }
                .font(.headline)
                Text(system.phoneDelivery ? "Phone alert received this session" : "No phone alert seen yet since Phone Link opened")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private func row(_ check: Check) -> some View {
        let status: LocalizedStringKey = check.passed == nil ? "Checking…" : check.passed == true ? "On" : "Off"
        let symbol = check.passed == nil ? "circle.dashed" : check.passed == true ? "checkmark.circle.fill" : "exclamationmark.circle.fill"
        let color: Color = check.passed == nil ? .secondary : check.passed == true ? .green : .orange
        return LabeledContent {
            HStack(spacing: 6) {
                Text(status)
                Image(systemName: symbol)
                    .foregroundStyle(color)
                    .accessibilityHidden(true)
            }
        } label: {
            Text(check.title)
        }
        .accessibilityElement(children: .combine)
    }
}
