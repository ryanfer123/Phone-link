import PhoneLinkKit
import SwiftUI

/// Notifications: a pause under way, access the phone still has to give, whether its notifications show
/// on this Mac and whether they can arrive, its battery, and how each app's notifications show.
struct SettingsNotificationsPane: View {
    @Environment(SettingsModel.self) private var model
    @AppStorage(PreferenceKeys.chargeAlertLevel) private var chargeAlertLevel = 0

    var body: some View {
        @Bindable var model = model
        Form {
            if !model.isAvailable {
                SettingsUnavailableNote()
            }
            if let paused = model.pausedUntilText {
                Section {
                    LabeledContent {
                        Button("Resume") { model.pausesAllNotifications = false }
                    } label: {
                        Label(paused, systemImage: "bell.slash")
                    }
                }
            }
            if let state = model.notificationsState, state.capable, !state.devicePermission {
                Section {
                    if state.lowRamDevice {
                        LabeledContent("Notification access", value: String(localized: "Not Supported"))
                    } else {
                        SettingsAccessRow(
                            title: "Notification access",
                            allowed: state.devicePermission,
                            pending: model.pendingRequests.contains(.notificationAccess)
                        ) {
                            Task { await model.requestNotificationAccess() }
                        }
                    }
                }
            }
            Section {
                Toggle("Show notifications from my phone", isOn: $model.showsPhoneNotifications)
                Toggle("Pause apps that send too many notifications", isOn: $model.pausesNoisyApps)
                    .disabled(!model.showsPhoneNotifications)
                if let state = model.notificationsState, state.capable, state.sensitivePromptOffered {
                    SettingsAccessRow(
                        title: "Sensitive content",
                        allowed: state.sensitivePermission,
                        pending: model.pendingRequests.contains(.sensitiveContent),
                        isOptional: true
                    ) {
                        Task { await model.requestSensitiveContent() }
                    }
                }
            }
            .disabled(!model.isAvailable)
            AlertDeliverySection()
            Section("Battery") {
                Toggle("Alert me when the phone's battery is low", isOn: $model.alertsLowBattery)
                Picker(selection: $chargeAlertLevel) {
                    Text("Off", comment: "Control state").tag(0)
                    ForEach(ChargeAlert.levels, id: \.self) { level in
                        Text("At \(level)%").tag(level)
                    }
                } label: {
                    Text("Alert me when the phone is charged")
                    Text("If battery protection is on, choose a level at or below the phone's limit.")
                }
                .pickerStyle(.menu)
            }
            .disabled(!model.isAvailable)
            // Per-app settings apply only while the phone reports its apps.
            if let state = model.notificationsState, state.appListSupported {
                Section {
                    if model.defaultChoice != nil {
                        DefaultRow()
                    }
                    ForEach(model.notificationApps) { app in
                        AppRow(app: app)
                    }
                } header: {
                    Text("Apps")
                } footer: {
                    Text("Apps appear here after they send a notification. Choosing Off for an app also stops your phone from sending its notifications.")
                }
                .disabled(!state.pcPermission)
            }
        }
        .settingsPaneForm()
        .onAppear {
            model.setNotificationsPaneVisible(true)
            model.reload()
        }
        .onDisappear { model.setNotificationsPaneVisible(false) }
        // Again once the engine starts while the pane is open.
        .task(id: model.isAvailable) { await model.notificationsPaneAppeared() }
    }
}

/// The default's pop-up: how notifications reach this Mac from apps without a choice of their own.
private struct DefaultRow: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        Picker("Default for Apps", selection: choice) {
            ForEach(SettingsModel.defaultChoices, id: \.self) { choice in
                Text(choice.title).tag(choice)
            }
        }
        .pickerStyle(.menu)
        .disabled(model.defaultPending)
    }

    private var choice: Binding<SettingsNotificationChoice> {
        Binding(
            get: { model.defaultChoice ?? .bannersAndList },
            set: { choice in
                Task { await model.setDefaultChoice(choice) }
            }
        )
    }
}

/// An app's pop-up: how its notifications reach this Mac; and while its banners are muted, until when
/// and the button that ends it.
private struct AppRow: View {
    let app: SettingsNotificationApp
    @Environment(SettingsModel.self) private var model

    var body: some View {
        LabeledContent {
            HStack {
                if app.mutedText != nil {
                    Button("Unmute") { model.unmute(packageName: app.packageName) }
                        .accessibilityLabel("Unmute \(app.name)")
                }
                Picker(app.name, selection: choice) {
                    ForEach(SettingsNotificationChoice.allCases, id: \.self) { choice in
                        Text(choice.title).tag(choice)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
            }
        } label: {
            HStack(spacing: 10) {
                PhoneAppIcon(packageName: app.packageName, size: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(app.name).lineLimit(1)
                    if let muted = app.mutedText {
                        Text(muted)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .disabled(model.pendingApps.contains(app.packageName))
    }

    private var choice: Binding<SettingsNotificationChoice> {
        Binding(
            get: { app.choice },
            set: { choice in
                Task { await model.setChoice(choice, forApp: app.packageName) }
            }
        )
    }
}
