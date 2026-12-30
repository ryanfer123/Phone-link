import PhoneLinkEngine
import PhoneLinkKit
import SwiftUI

/// The main window: a sidebar of the phone and its sections, then the section's own columns — Messages,
/// Notifications, Calls and Contacts are list-detail (three columns with the sidebar), Photos and Apps
/// are grids (two).
/// Until the engine runs, the window shows where the start is instead.
struct MainWindow: View {
    @Environment(EngineController.self) private var controller
    @Environment(AppNavigator.self) private var navigator

    /// The user hid the sidebar: every section's split view follows it.
    @State private var sidebarHidden = false
    /// Overview's entrance was played, once for the window.
    @State private var overviewAppeared = false
    /// The section was chosen in the sidebar: the next section's sidebar takes the focus back.
    @State private var choseInSidebar = false

    private var sidebar: some View {
        @Bindable var navigator = navigator
        return Sidebar(selection: $navigator.section, choseInSidebar: $choseInSidebar)
    }

    private var twoColumns: Binding<NavigationSplitViewVisibility> { visibility(hidden: .detailOnly) }

    /// With a list column between, hiding the sidebar leaves two columns.
    private var threeColumns: Binding<NavigationSplitViewVisibility> { visibility(hidden: .doubleColumn) }

    private func visibility(hidden: NavigationSplitViewVisibility) -> Binding<NavigationSplitViewVisibility> {
        Binding(
            get: { sidebarHidden ? hidden : .all },
            set: { sidebarHidden = $0 == hidden || $0 == .detailOnly }
        )
    }

    var body: some View {
        Group {
            if controller.phase == .running {
                switch navigator.section {
                case .overview:
                    NavigationSplitView(columnVisibility: twoColumns) {
                        sidebar
                    } detail: {
                        LinkOverview(appeared: $overviewAppeared)
                    }
                case .messages:
                    NavigationSplitView(columnVisibility: threeColumns) {
                        sidebar
                    } content: {
                        ConversationListColumn()
                    } detail: {
                        ConversationDetailColumn()
                    }
                case .notifications:
                    NavigationSplitView(columnVisibility: threeColumns) {
                        sidebar
                    } content: {
                        NotificationListColumn()
                    } detail: {
                        NotificationDetailColumn()
                    }
                case .calls:
                    NavigationSplitView(columnVisibility: threeColumns) {
                        sidebar
                    } content: {
                        CallListColumn()
                    } detail: {
                        CallDetailColumn()
                    }
                case .contacts:
                    NavigationSplitView(columnVisibility: threeColumns) {
                        sidebar
                    } content: {
                        ContactListColumn()
                    } detail: {
                        ContactDetailColumn()
                    }
                case .photos:
                    NavigationSplitView(columnVisibility: twoColumns) {
                        sidebar
                    } detail: {
                        PhotoGridColumn()
                    }
                case .apps:
                    NavigationSplitView(columnVisibility: twoColumns) {
                        sidebar
                    } detail: {
                        AppsColumn()
                    }
                }
            } else {
                EngineStateView()
            }
        }
        // Room for the sidebar, a list and a readable conversation; and for the phone area, four
        // sections, a transfer and what plays, all at once.
        .frame(minWidth: 1000, minHeight: 640)
    }
}

/// The sidebar: the phone and its status on top, whatever section is selected; the sections below;
/// and at the bottom what is happening now (a transfer, what plays on the phone) over the phone's
/// controls, which stay where they are when that comes and goes.
/// The phone's wallpaper shows behind it while the user keeps it on. Its toolbar has the Settings button.
private struct Sidebar: View {
    @Binding var selection: AppSection
    @Binding var choseInSidebar: Bool
    @FocusState private var focused: Bool
    @Environment(MessagesModel.self) private var messages
    @Environment(NotificationsModel.self) private var notifications
    @Environment(PhoneAppsModel.self) private var phoneApps
    @Environment(ContactsModel.self) private var contacts
    @Environment(CallsModel.self) private var calls

    /// The sections listed: Calls only for an Android phone with calling, Contacts only for a phone
    /// that syncs its contacts, Apps only while the phone opens its apps on this Mac.
    private var sections: [AppSection] {
        AppSection.allCases.filter { section in
            switch section {
            case .calls: calls.isViewVisible
            case .contacts: contacts.isViewVisible
            case .apps: phoneApps.isViewVisible
            case .overview, .notifications, .messages, .photos: true
            }
        }
    }

    var body: some View {
        List(selection: Binding<AppSection?>(get: { selection }, set: { if let s = $0 { choose(s) } })) {
            ForEach(sections) { section in
                SectionRow(section: section, count: badge(for: section))
                    .tag(section)
            }
        }
        .focused($focused)
        .onAppear {
            guard choseInSidebar else { return }
            choseInSidebar = false
            focused = true
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            PhoneArea()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                SidebarActivity()
                PhoneControls()
            }
        }
        .phoneWallpaperBackground()
        .navigationSplitViewColumnWidth(min: 320, ideal: 320, max: 380)
        .modifier(SettingsToolbarButton())
        .onChange(of: phoneApps.isViewVisible) { _, visible in
            if !visible && selection == .apps {
                selection = .messages
            }
        }
        .onChange(of: calls.isViewVisible) { _, visible in
            if !visible && selection == .calls {
                selection = .messages
            }
        }
        .onChange(of: contacts.isViewVisible) { _, visible in
            if !visible && selection == .contacts {
                selection = .messages
            }
        }
    }

    /// Each section has a split view of its own, so its sidebar is a new one without the focus.
    private func choose(_ section: AppSection) {
        guard section != selection else { return }
        choseInSidebar = true
        selection = section
    }

    /// The same counts as on the Dock icon and in the menu bar extra.
    private func badge(for section: AppSection) -> Int {
        DockBadge.count(of: section, in: DockBadge.Sections(messages: messages, calls: calls, notifications: notifications))
    }
}

/// A section's row: its symbol on a tile of its color, the one it has in Overview, its name, and how
/// many things wait in it.
private struct SectionRow: View {
    let section: AppSection
    let count: Int

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(color.gradient, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .accessibilityHidden(true)
            Text(section.title).lineLimit(1)
            Spacer(minLength: 8)
            if count > 0 {
                Text(count, format: .number)
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    // Not secondary, which the sidebar's material fades until it is hard to read.
                    .foregroundStyle(.primary.opacity(0.85))
                    .padding(.horizontal, 7)
                    .frame(minWidth: 20, minHeight: 18)
                    .background(.primary.opacity(0.14), in: Capsule())
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch section {
        case .overview: "house.fill"
        case .notifications: "bell.fill"
        case .messages: "message.fill"
        case .calls: "phone.fill"
        case .contacts: "person.fill"
        case .photos: "photo.stack.fill"
        case .apps: "square.grid.2x2.fill"
        }
    }

    private var color: Color {
        switch section {
        case .overview: .blue
        case .notifications: .orange
        case .messages: .green
        case .calls: .mint
        case .contacts: .gray
        case .photos: .indigo
        case .apps: .pink
        }
    }
}

/// The sidebar's Settings button, at the trailing end of the sidebar's part of the toolbar. Before
/// macOS 26 a toolbar has no flexible space, so there the button follows the window controls.
private struct SettingsToolbarButton: ViewModifier {
    @Environment(\.openSettings) private var openSettings

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.toolbar {
                ToolbarSpacer(.flexible)
                ToolbarItem { button }
            }
        } else {
            content.toolbar {
                ToolbarItem { button }
            }
        }
    }

    private var button: some View {
        Button {
            openSettings()
        } label: {
            Label("Settings", systemImage: "gearshape")
        }
        .help("Settings")
    }
}

/// What the window shows while the engine is not running.
private struct EngineStateView: View {
    @Environment(EngineController.self) private var controller
    @Environment(AppNavigator.self) private var navigator

    var body: some View {
        switch controller.phase {
        case .idle, .starting:
            ProgressView("Connecting to your phone…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .webSignIn:
            ContentUnavailableView {
                Label("Sign In to Continue", systemImage: "person.crop.circle")
            } description: {
                Text("Finish signing in to your Microsoft account in the sign-in window.")
            } actions: {
                Button("Show Sign-In") { navigator.showSignIn() }
                    .buttonStyle(.borderedProminent)
            }
        case .signedOut:
            ContentUnavailableView {
                Label("Signed Out", systemImage: "person.crop.circle")
            } description: {
                Text("Sign in with the Microsoft account your phone uses with Link to Windows.")
            } actions: {
                Button("Sign In") { controller.start() }
                    .buttonStyle(.borderedProminent)
            }
        case .selectingPhone:
            ContentUnavailableView {
                Label("Choose Your Phone", systemImage: "iphone")
            } description: {
                PhonePickerView()
                    .frame(maxWidth: 360)
            }
        case let .failed(message):
            ContentUnavailableView {
                Label("Phone Link Couldn't Connect", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") { controller.start() }
                    .buttonStyle(.borderedProminent)
            }
        case .accountRemoved:
            ContentUnavailableView {
                Label("Sign In Again", systemImage: "person.crop.circle.badge.exclamationmark")
            } description: {
                Text("This Mac was removed from your Microsoft account's devices.")
            } actions: {
                Button("Sign In") { controller.start() }
                    .buttonStyle(.borderedProminent)
            }
        case .running:
            // The window shows the sections while the engine runs.
            EmptyView()
        }
    }
}
