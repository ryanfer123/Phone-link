import AppKit
import PhoneLinkEngine
import PhoneLinkKit

extension AppDelegate {
    /// Opens Quick Find, or closes it. Until the engine runs there is nothing to find, so the main
    /// window opens and says what is missing.
    func toggleQuickFind() {
        guard controller.phase == .running else {
            showMainWindow()
            return
        }
        quickFind.toggle()
    }

    /// What Quick Find searches: each list only while its section shows it.
    func quickFindCandidates() -> [QuickFindSection] {
        [
            QuickFindSection(.actions, quickFindActions()),
            QuickFindSection(.messages, messages.showsConversations ? QuickFind.items(conversations: messages.conversations) : []),
            QuickFindSection(.contacts, contacts.isViewVisible && contacts.content == .list ? QuickFind.items(contacts: contacts.contacts) : []),
            QuickFindSection(.apps, phoneApps.isViewVisible ? QuickFind.items(apps: phoneApps.apps) : []),
            QuickFindSection(.notifications, notifications.content == .list ? QuickFind.items(notifications: notifications.notifications) : []),
        ]
    }

    /// The commands that apply now: the phone's controls while it is connected, then the sections.
    private func quickFindActions() -> [QuickFindItem] {
        var items: [QuickFindItem] = []
        func add(_ action: QuickFindAction, _ title: String, _ symbol: String, subtitle: String? = nil) {
            items.append(QuickFindItem(.action(action), title: title, subtitle: subtitle ?? "", symbol: symbol))
        }
        func add(_ action: QuickFindAction, _ tile: PhoneControlTile?) {
            guard let tile, tile.isEnabled else { return }
            add(action, tile.title, tile.symbol, subtitle: tile.state)
        }

        if controller.connected {
            if mirroring.isOffered { add(.phoneScreen, String(localized: "Open Phone Screen"), "iphone") }
            if fileTransfer.canSend { add(.sendFiles, String(localized: "Send Files to Phone…"), "arrow.up.doc") }
            if !messages.isGated { add(.newMessage, String(localized: "New Message"), "square.and.pencil") }
            add(.findPhone, deviceStatus.findPhoneTile)
            add(.doNotDisturb, deviceStatus.doNotDisturbTile)
            add(.hotspot, hotspot.tile)
        } else {
            add(.reconnect, String(localized: "Reconnect"), "arrow.clockwise")
        }
        for section in AppSection.allCases where isListed(section) {
            add(.section(section), section.title, section.symbol)
        }
        add(.settings, String(localized: "Settings"), "gearshape")
        return items
    }

    /// The main window's sidebar lists `section`.
    func isListed(_ section: AppSection) -> Bool {
        switch section {
        case .calls: calls.isViewVisible
        case .contacts: contacts.isViewVisible
        case .apps: phoneApps.isViewVisible
        case .overview, .notifications, .messages, .photos: true
        }
    }

    func performQuickFind(_ target: QuickFindItem.Target) {
        switch target {
        case let .action(action): perform(action)
        case let .conversation(threadId): navigator.showConversation(threadId)
        case let .contact(id, _): navigator.showContact(id)
        case let .app(packageName):
            NSApp.activate()
            phoneApps.launch(.app(packageName: packageName))
        case let .notification(key, _): navigator.showNotification(key)
        }
    }

    /// Shows the new message in the main window, as far as it was written.
    func startNewMessage() {
        messages.startNewMessage()
        navigator.show(.messages)
    }

    private func perform(_ action: QuickFindAction) {
        switch action {
        case let .section(section): navigator.show(section)
        case .newMessage: startNewMessage()
        case .sendFiles: navigator.showSendFiles()
        case .phoneScreen:
            NSApp.activate()
            mirroring.openPhoneScreen()
        case .findPhone: deviceStatus.findPhone()
        case .doNotDisturb: deviceStatus.toggleDoNotDisturb()
        case .hotspot: hotspot.toggle()
        case .reconnect: controller.refresh()
        case .settings: DeviceStatusModel.openSettingsWindow()
        }
    }
}
