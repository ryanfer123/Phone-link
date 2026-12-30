import AppKit
import PhoneLinkEngine
import PhoneLinkKit
import SwiftUI

/// The sign-in window: it hosts Microsoft's sign-in page in a web view while the engine waits, and
/// answers the engine with what the page posts. Before the first sign-in it shows a one-time notice
/// that this Mac is registered with the account as a Windows device. The app closes the window once
/// the engine starts.
struct SignInView: View {
    @Environment(EngineController.self) private var controller
    @AppStorage("didSeeDeviceRegistrationNotice") private var didSeeNotice = false

    var body: some View {
        VStack(spacing: 14) {
            content
        }
        .frame(width: 520, height: 600)
        .ignoresSafeArea()
    }

    @ViewBuilder private var content: some View {
        switch controller.phase {
        case let .webSignIn(signIn):
            if signIn.request.kind == .login && !didSeeNotice {
                notice
            } else {
                webView(signIn)
            }
        case .selectingPhone:
            titled("Choose Your Phone")
            PhonePickerView()
        case .signedOut:
            titled("Sign In to Connect Your Phone")
            explanation("You're signed out. Sign in with the Microsoft account your phone uses with Link to Windows.")
            signInButton
        case .accountRemoved:
            titled("Sign In Again")
            explanation("This Mac was removed from your Microsoft account's devices.")
            signInButton
        case let .failed(message):
            titled("Phone Link Couldn't Connect")
            explanation(Text(message))
            Button("Try Again") { controller.start() }.keyboardShortcut(.defaultAction)
        case .idle, .starting:
            titled("Sign In to Connect Your Phone")
            waiting("Connecting…")
        case .running:
            titled("Signed In")
        }
    }

    private var notice: some View {
        GalaxyWelcome { didSeeNotice = true }
    }

    private func webView(_ signIn: WebSignIn) -> some View {
        VStack(spacing: 0) {
            WebSignInWebView(
                request: signIn.request,
                onResult: { json in controller.completeWebSignIn(json: json) },
                onCannotLoad: {
                    // Only while this page is still the one shown.
                    if case let .webSignIn(current) = controller.phase, current.requestId == signIn.requestId {
                        controller.cancelWebSignIn(declined: false)
                    }
                }
            )
            // One web view per request: a consent page that follows the sign-in page must not reuse the
            // finished view and its coordinator.
            .id(signIn.requestId)
            HStack {
                Button("Cancel") { controller.cancelWebSignIn(declined: true) }
                    .keyboardShortcut(.cancelAction)
                Spacer()
            }
            .padding(10)
        }
    }

    private var signInButton: some View {
        Button("Sign In") { controller.start() }.keyboardShortcut(.defaultAction)
    }

    private func titled(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.title2.weight(.semibold)).multilineTextAlignment(.center).padding(.top, 24)
    }

    private func explanation(_ text: LocalizedStringKey) -> some View {
        explanation(Text(text))
    }

    private func explanation(_ text: Text) -> some View {
        text
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 28)
    }

    private func waiting(_ text: LocalizedStringKey) -> some View {
        HStack(spacing: 6) {
            ProgressView().controlSize(.small)
            Text(text).foregroundStyle(.secondary)
        }
        .font(.callout)
    }
}

/// This page precedes the Microsoft web view. No device list or test pairing data is needed.
struct GalaxyWelcome: View {
    let proceed: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 76, height: 76).accessibilityHidden(true)
            VStack(spacing: 5) {
                Text("Connect your Galaxy phone")
                    .font(.system(size: 25, weight: .bold))
                Text("Use Link to Windows on your phone.")
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 16) {
                row("wifi", "Join the same Wi-Fi network", "Keep your phone unlocked and nearby.")
                row("gearshape", "Open Link to Windows", "On your Galaxy, go to Settings → Connected devices → Link to Windows and turn it on.")
                row("qrcode.viewfinder", "Choose your phone or scan a code", "Sign in here with the same Microsoft account. Select your phone or pair a new one.")
            }
            .padding(18)
            .background(.quaternary.opacity(0.55), in: RoundedRectangle(cornerRadius: 16))
            Text("This independent app registers your Mac as a Windows device with Microsoft. Resetting the app may leave the device listed on your account.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("Continue to Microsoft", action: proceed)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .padding(.horizontal, 34)
        .frame(width: 520, height: 600)
    }

    private func row(_ icon: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: icon)
                .font(.title2).foregroundStyle(Color.accentColor)
                .frame(width: 28, height: 26).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
