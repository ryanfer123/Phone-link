import Foundation
import Observation
import os
import PhoneLinkEngine

private let logger = AppLog(category: "engine")

/// A Microsoft-account sign-in (or per-client-id consent) page the engine asks the app to host in a
/// web view, while `Engine.start()` waits or when the running engine needs one (a token to renew).
/// `requestId` identifies it when answering the engine.
public struct WebSignIn: Equatable, Sendable {
    public let requestId: String
    public let request: WebSignInRequest

    public init(requestId: String, request: WebSignInRequest) {
        self.requestId = requestId
        self.request = request
    }
}

/// Owns the engine for the app: starts it, follows its session state, and hands the feature objects to
/// the models. Everything here runs on the main actor; the engine's own work runs on its runtime.
@MainActor
@Observable
public final class EngineController {
    public enum Phase: Equatable, Sendable {
        /// Not started yet.
        case idle
        case starting
        /// The engine waits for the user to complete this sign-in / consent page in a web view, for a
        /// start or for the running session.
        case webSignIn(WebSignIn)
        /// Signed in; no phone is selected: the user picks one of `phones`.
        case selectingPhone
        case running
        /// The last start failed; `start()` tries again.
        case failed(message: String)
        /// The account was removed while the engine ran; `start()` signs in and enrolls anew.
        case accountRemoved
        /// The user signed out; `start()` signs in as any account.
        case signedOut
    }

    public private(set) var phase: Phase = .idle
    /// The account's linked phones the user can select (filled while `selectingPhone`, and by
    /// `reloadPhones()`).
    public private(set) var phones: [PhoneChoice] = []
    /// The selected phone, once the engine has started.
    public private(set) var phone: PhoneInfo?
    /// The platform session with the phone is up.
    public private(set) var connected = false
    /// The phone turned every feature off for this Mac.
    public private(set) var allFeaturesDisabled = false
    /// Link to Windows on the phone is too old for this Mac: the user is asked to update it.
    public var needsLinkToWindowsUpdate: Bool { phone?.needsLinkToWindowsUpdate ?? false }
    /// This app is too old for the phone's service: the user is asked to update it. When set,
    /// `needsLinkToWindowsUpdate` is not.
    public var needsAppUpdate: Bool { phone?.needsAppUpdate ?? false }
    /// Why the last connect the user or the app's activation started did not reach the phone; `nil`
    /// once a connect succeeds or the session is up.
    public var connectFailure: String? { failedConnect.flatMap(UserText.failure) }
    private var failedConnect: RequestOutcome?
    /// A connect the user asked for is under way: until it ends, the session comes up, or
    /// `reconnectTimeout` passes.
    public private(set) var reconnecting = false

    public let hub: EngineEventHub
    public let notifications: any NotificationsApiProtocol
    public let messaging: any MessagingApiProtocol
    public let contacts: any ContactsApiProtocol
    public let calling: any CallingApiProtocol
    public let photos: any PhotosApiProtocol
    public let remoteSnipping: any RemoteSnippingApiProtocol
    public let fileTransfer: any FileTransferApiProtocol
    public let phoneFiles: any PhoneFilesApiProtocol
    public let connectedCamera: any ConnectedCameraApiProtocol
    public let phoneApps: any PhoneAppsApiProtocol
    public let screenMirroring: any ScreenMirroringApiProtocol
    public let deviceStatus: any DeviceStatusApiProtocol
    public let wallpaper: any WallpaperApiProtocol
    public let clipboard: any ClipboardApiProtocol
    public let remoteControl: any RemoteControlApiProtocol
    public let audio: any AudioApiProtocol
    public let hotspot: any HotspotApiProtocol
    public let phoneApi: any PhoneApiProtocol
    public let pairing: any PairingApiProtocol

    /// Called when the phone asks to bring the window forward (with its `ms-phone:` URI).
    public var onBringWindowForward: ((String) -> Void)?
    /// Called when a start ends signed in with no phone selected: the app shows the phone picker.
    public var onPhoneSelectionNeeded: (() -> Void)?
    /// Called when a sign-in page the running session asked for is done and the window is back to the
    /// phone: the app closes the sign-in window. After a start's sign-in page, the window closes when the
    /// start ends instead.
    public var onSessionSignInDone: (() -> Void)?

    private let engine: any EngineProtocol
    private var startTask: Task<Void, Never>?
    /// The phase a sign-in page interrupted while no start or phone selection was under way (the
    /// engine asked for a sign-in or consent during the session): the window returns to it when the
    /// page is done.
    private var phaseBeforeSignIn: Phase?
    /// Responses to notifications that arrived while the phase was not `.running` — the click that
    /// launched the app, or one during a sign-in page or a phone choice — sent once it is.
    private var pendingResponses: [(id: String, userInfo: [String: String], response: NotificationResponse)] = []
    /// Ends `reconnecting` when nothing else does: the engine reports no end of a connect whose request
    /// it could not build.
    @ObservationIgnored private var reconnectTimer: Task<Void, Never>?
    private let reconnectTimeout: Duration

    /// The engine's `request_timeout` (120 s), by which an immediate connect has ended, and a margin.
    public static let reconnectTimeout: Duration = .seconds(130)

    public init(engine: any EngineProtocol, hub: EngineEventHub, reconnectTimeout: Duration = EngineController.reconnectTimeout) {
        self.engine = engine
        self.hub = hub
        self.reconnectTimeout = reconnectTimeout

        notifications = engine.notifications()
        messaging = engine.messaging()
        contacts = engine.contacts()
        calling = engine.calling()
        photos = engine.photos()
        remoteSnipping = engine.remoteSnipping()
        fileTransfer = engine.fileTransfer()
        phoneFiles = engine.phoneFiles()
        connectedCamera = engine.connectedCamera()
        phoneApps = engine.phoneApps()
        screenMirroring = engine.screenMirroring()
        deviceStatus = engine.deviceStatus()
        wallpaper = engine.wallpaper()
        clipboard = engine.clipboard()
        remoteControl = engine.remoteControl()
        audio = engine.audio()
        hotspot = engine.hotspot()
        phoneApi = engine.phone()
        pairing = engine.pairing()

        hub.onEvent { [weak self] event in
            self?.handle(event)
        }
    }

    /// Starts the engine unless a start is under way. While it waits for sign-in the phase is
    /// `webSignIn`; a start that fails leaves `failed` and can be tried again.
    public func start() {
        guard startTask == nil else { return }
        endReconnecting()
        phase = .starting
        phaseBeforeSignIn = nil
        startTask = Task { [weak self, engine] in
            do {
                let status = try await engine.start()
                if status.needsPhoneSelection {
                    self?.awaitPhoneSelection()
                } else {
                    self?.started()
                }
            } catch {
                self?.startFailed(error, subject: "engine not started")
            }
        }
    }

    private func started() {
        startTask = nil
        phaseBeforeSignIn = nil
        phase = .running

        reloadPhone()
        reloadPhones()
        hub.postStarted()
        sendPendingResponses()
    }

    /// Sends the notification responses held while the phase was not `.running`.
    private func sendPendingResponses() {
        let responses = pendingResponses
        pendingResponses = []
        for pending in responses {
            send(id: pending.id, userInfo: pending.userInfo, response: pending.response)
        }
    }

    private func awaitPhoneSelection() {
        startTask = nil
        reloadPhones()
        phase = .selectingPhone
        onPhoneSelectionNeeded?()
    }

    /// Re-reads the account's linked phones.
    public func reloadPhones() {
        do {
            phones = try phoneApi.phones().galaxyFirst
        } catch FeatureApiError.NotStarted {
            phones = []
        } catch {
            logger.error("linked phones not read: \(error: error)")
            phones = []
        }
    }

    /// The user selected the phone `id`: the first selection starts the phone session; a later one
    /// switches to it (the previous phone is disconnected) and every model reloads for it.
    public func selectPhone(_ id: String) {
        guard startTask == nil else { return }
        endReconnecting()
        if phase == .selectingPhone { phase = .starting }
        startTask = Task { [weak self, phoneApi] in
            do {
                try await phoneApi.select(id: id)
                self?.started()
            } catch {
                self?.startFailed(error, subject: "phone not selected")
            }
        }
    }

    private func startFailed(_ error: Error, subject: StaticString) {
        startTask = nil
        phaseBeforeSignIn = nil
        logger.error("\(subject.description, privacy: .public): \(error: error)")

        // A start that finds the account removed announces it before it fails; that state says
        // what to do (sign in again).
        guard phase != .accountRemoved else { return }
        phase = .failed(message: UserText.describe(error))
    }

    /// The start under way, for tests to wait on.
    var pendingStart: Task<Void, Never>? { startTask }

    /// The user asked to reconnect to the phone now: an immediate connect while the engine runs, a
    /// start when none ran or the last one ended, and nothing while a start is under way (it
    /// connects when it finishes).
    public func refresh() {
        switch phase {
        case .running:
            beginReconnecting()
            do {
                try engine.refresh()
            } catch {
                logger.error("reconnect not started: \(error: error)")
                endReconnecting()
                phase = .failed(message: UserText.describe(error))
            }
        case .idle, .failed, .accountRemoved:
            start()
        case .starting, .webSignIn, .selectingPhone, .signedOut:
            break
        }
    }

    private func beginReconnecting() {
        reconnecting = true
        reconnectTimer?.cancel()
        reconnectTimer = Task { [weak self, reconnectTimeout] in
            try? await Task.sleep(for: reconnectTimeout)
            guard !Task.isCancelled else { return }
            logger.notice("the engine reported no end of the reconnect")
            self?.endReconnecting()
        }
    }

    private func endReconnecting() {
        reconnectTimer?.cancel()
        reconnectTimer = nil
        if reconnecting { reconnecting = false }
    }

    /// Why the phone is not connected and what to check, or what to update: the same wherever it shows.
    /// `nil` while it is connected and nothing needs an update.
    public var connectionAdvice: String? {
        if allFeaturesDisabled {
            String(localized: "Turn on Link to Windows on your phone, then reconnect.")
        } else if !connected {
            offlineAdvice
        } else if needsAppUpdate {
            String(localized: "Update Phone Link on this Mac.")
        } else if needsLinkToWindowsUpdate {
            String(localized: "Update Link to Windows on your phone, then reconnect.")
        } else {
            nil
        }
    }

    private var offlineAdvice: String {
        let check = String(localized: "Open Link to Windows on your phone and check that both devices are on the same Wi-Fi.")
        guard let failedConnect, let failure = UserText.failure(failedConnect) else { return check }
        switch failedConnect {
        case .timedOut, .connectionFailed, .sendFailed:
            // These say only that the phone was not reached.
            return "\(failure) \(check)"
        case .failure, .resourceFailed, .invalidRequest, .databaseFailure, .unknown, .canceled:
            // These name nothing the user could act on.
            return check
        default:
            return failure
        }
    }

    /// The app became active (`true`) or resigned active.
    public func setForeground(_ foreground: Bool) {
        engine.setForeground(foreground: foreground)
    }

    /// The Mac's screen was locked or unlocked, or it sleeps or woke.
    public func systemEvent(_ event: SystemEvent) {
        engine.systemEvent(event: event)
    }

    /// What the user did with a notification the engine posted: held until the phase is `.running`
    /// (after a start, a sign-in page or a phone choice), dropped once the account that posted it was
    /// removed or signed out. Each response goes to the phone its notification came from.
    public func notificationResponse(id: String, userInfo: [String: String], response: NotificationResponse) {
        switch phase {
        case .running:
            send(id: id, userInfo: userInfo, response: response)
        case .idle, .starting, .webSignIn, .selectingPhone, .failed:
            pendingResponses.append((id, userInfo, response))
        case .accountRemoved, .signedOut:
            logger.debug("notification response dropped; its account was removed")
        }
    }

    private func send(id: String, userInfo: [String: String], response: NotificationResponse) {
        do {
            try engine.notificationResponse(id: id, userInfo: userInfo, response: response)
        } catch {
            logger.error("notification response not sent: \(error: error)")
        }
    }

    /// Ends the phone session (the app quits).
    public func stop() async {
        do {
            try await engine.stop()
        } catch {
            logger.notice("engine stop failed: \(error: error)")
        }
    }

    /// Whether the user can sign out now: not while a start or a phone selection is under way (it
    /// would go on for the account being signed out), nor once signed out.
    public var canSignOut: Bool {
        startTask == nil && phase != .signedOut
    }

    /// The user's sign-out, local only: the engine ends the phone session, both PC identities forget
    /// the Microsoft account, and this Mac's copies of the phone's data are deleted. The models drop
    /// what they show, as at an account removal; `start()` then signs in as any account.
    public func signOut() async throws {
        guard canSignOut else { return }
        try await engine.signOut()

        endReconnecting()
        pendingResponses = []
        phone = nil
        phones = []
        connected = false
        allFeaturesDisabled = false
        failedConnect = nil
        phaseBeforeSignIn = nil

        hub.post(.accountRemoved)
        phase = .signedOut
    }

    /// This Mac's device-bound registration (device PUID and its `distinguishedDeviceId`s), or `nil`
    /// when the machine is not registered.
    public func deviceRegistration() -> DeviceRegistration? {
        engine.deviceRegistration()
    }

    /// Resets the machine's device registration: deletes this Mac's records from the account, signs
    /// out, and forgets the device credential. The next sign-in registers it afresh. Behaves like a
    /// sign-out for the app's state.
    public func resetDeviceRegistration() async throws {
        guard canSignOut else { return }
        try await engine.resetDeviceRegistration()

        endReconnecting()
        pendingResponses = []
        phone = nil
        phones = []
        connected = false
        allFeaturesDisabled = false
        failedConnect = nil
        phaseBeforeSignIn = nil

        hub.post(.accountRemoved)
        phase = .signedOut
    }

    /// The web view finished the current sign-in / consent page with the JSON the page posted. The
    /// engine resumes the start, or the session that asked for the page; a further page may follow.
    public func completeWebSignIn(json: String) {
        guard case let .webSignIn(signIn) = phase else { return }
        engine.completeWebSignIn(requestId: signIn.requestId, resultJson: json)
        leaveSignIn()
    }

    /// The user closed the web view (`declined`) or it could not run. A start under way fails and can
    /// retry; a page the engine asked for during the session returns the window to where it was.
    public func cancelWebSignIn(declined: Bool) {
        guard case let .webSignIn(signIn) = phase else { return }
        engine.cancelWebSignIn(requestId: signIn.requestId, declined: declined)
        if startTask == nil {
            leaveSignIn()
        }
    }

    /// The sign-in page is done. A start or phone selection under way waits for its result
    /// (`starting`). A page the engine asked for during the session returns the window to the phase it
    /// interrupted; back on the phone, the responses held meanwhile are sent and the sign-in window
    /// closes.
    private func leaveSignIn() {
        let previous = phaseBeforeSignIn
        phaseBeforeSignIn = nil
        guard startTask == nil, let previous else {
            phase = .starting
            return
        }

        phase = previous
        if previous == .running {
            sendPendingResponses()
            onSessionSignInDone?()
        }
    }

    private func handle(_ event: EngineEvent) {
        switch event {
        case let .webSignInRequested(requestId, request):
            if startTask == nil, phaseBeforeSignIn == nil {
                if case .webSignIn = phase {} else { phaseBeforeSignIn = phase }
            }
            phase = .webSignIn(WebSignIn(requestId: requestId, request: request))
        case let .phoneSession(connected, _):
            self.connected = connected
            if connected {
                failedConnect = nil
                endReconnecting()
            }
            reloadPhone()
        case .phoneUnlinked:
            endReconnecting()
            // The selected phone left the account's linked devices: the user picks another one (or
            // pairs one) in the phone picker, as after a start that finds no phone selected. The
            // models drop the phone's data on the same event. A start or selection under way settles
            // the phase itself when it ends; a sign-in page the session asked for is dropped.
            guard startTask == nil else { return }
            if case let .webSignIn(signIn) = phase {
                engine.cancelWebSignIn(requestId: signIn.requestId, declined: false)
            }
            phaseBeforeSignIn = nil
            phone = nil
            connected = false
            allFeaturesDisabled = false
            failedConnect = nil
            reloadPhones()
            phase = .selectingPhone
            onPhoneSelectionNeeded?()
        case .accountRemoved:
            endReconnecting()
            phaseBeforeSignIn = nil
            phase = .accountRemoved
            connected = false
        case let .allFeaturesDisabled(disabled):
            allFeaturesDisabled = disabled
        case .phoneChanged:
            reloadPhone()
        case let .bringWindowForward(uri):
            onBringWindowForward?(uri)
        case let .connectCompleted(immediate, outcome):
            if immediate {
                endReconnecting()
            }
            if UserText.failure(outcome) != nil {
                // A background connect's failure is retried without the user; it is not news.
                if immediate {
                    failedConnect = outcome
                }
            } else {
                failedConnect = nil
            }
        case .notifications, .clipboard, .deviceStatus, .messaging, .contacts, .calling, .photos, .remoteControl, .wallpaper, .remoteSnipping, .fileTransfer, .phoneFiles, .connectedCamera, .phoneApps, .screenMirroring, .audio, .pairing, .resync:
            break
        }
    }

    private func reloadPhone() {
        let info: PhoneInfo
        do {
            info = try phoneApi.info()
        } catch FeatureApiError.NotStarted, FeatureApiError.NoPhone {
            return
        } catch {
            logger.notice("phone not read: \(error: error); the last one read stays shown")
            return
        }

        phone = info
        if info.connected, !connected {
            endReconnecting()
        }
        connected = info.connected
        allFeaturesDisabled = info.allFeaturesDisabled
    }
}

public extension PhoneChoice {
    /// A Samsung phone, whose One UI has Link to Windows built in.
    var isGalaxy: Bool {
        GalaxyModel.matches(name: name, model: model)
    }
}

public enum GalaxyModel {
    /// The account may use a personal nickname and expose only a hardware code: "SM-S942B", or the "SC-"
    /// and "SCG" codes of Japan's carriers.
    public static func matches(name: String, model: String?) -> Bool {
        [model, name].compactMap { $0 }.contains { field in
            field.uppercased().replacingOccurrences(of: "_", with: "-")
                .range(of: #"^(SM-[A-Z]\d|SC-\d\d[A-Z]|SCG\d\d)|\b(GALAXY|SAMSUNG)\b"#, options: .regularExpression) != nil
        }
    }
}

public extension Array where Element == PhoneChoice {
    /// Preserve account order within each group. Selecting a row never initiates a connection.
    var galaxyFirst: [PhoneChoice] {
        filter(\.isGalaxy) + filter { !$0.isGalaxy }
    }

    /// The phone in use, the only one, or the Samsung phone: of several, the one seen last, as people
    /// keep the phone they replaced on their account.
    var suggestedPhoneID: String? {
        if let current = first(where: { $0.selected }) { return current.id }
        if count == 1 { return first?.id }
        let galaxies = filter(\.isGalaxy).sorted { $0.lastSeen > $1.lastSeen }
        guard let newest = galaxies.first else { return nil }
        return galaxies.count == 1 || newest.lastSeen > galaxies[1].lastSeen ? newest.id : nil
    }
}
