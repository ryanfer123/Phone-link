# From the Windows package to a Mac client

## Evidence collected before implementation

The supplied phone-link-1-26112-114-0.appxbundle is 169,986,534 bytes. Its SHA-256 is
`45891eb43abc39eb95830d0612eb418b865b03ad6dc24991e97624d9c28a80cf`.
The identity in the bundle manifest is Microsoft.YourPhone 1.26112.114.0.
This identifies the input by contents. It does not establish publisher authenticity.
I inspected the ZIP directories, manifests, module names, feature group counts and PE
headers locally. I did not run the Windows application, observe its network traffic
or establish interoperability with Microsoft's account or pairing services.

The outer archive contains 182 entries. The stubs target Windows.Desktop 10.0.19041.0.
The two full packages each contain 1,130 entries and target Windows.Desktop
10.0.22631.0. Both declare the following runtime dependencies.

| Dependency | Minimum |
| --- | --- |
| Microsoft.WindowsAppRuntime.2 | 2.4.0.0 |
| Microsoft.VCLibs.140.00.UWPDesktop | 14.0.33728.0 |

Both PhoneExperienceHost.exe (app entry point) and YourPhoneAppProxyHost.exe,
as well as PhoneExperienceHost.dll and YourPhone.AppCore.WinRT.dll, have Windows
[PE headers](https://learn.microsoft.com/en-us/windows/win32/debug/pe-format).
Machine types are 0xaa64 in ARM64 and 0x8664 in x64. The ARM CPU match alone
cannot supply a Mach-O loader, WinRT, COM, or Windows system services on macOS.
The manifests register ms-phone, tel and sms handlers, startup and background
tasks, COM servers, a share target and phone call activation. They request
Bluetooth, radios, contacts, call management and full trust. The package also
includes WinRT.Host.dll, background task metadata and a ScreenMirroring directory.
These declarations indicate integration points. They do not prove runtime behavior.

Run `python3 script/inspect_bundle.py /path/to/input.appxbundle` to repeat the
inspection without extracting, executing or redistributing Microsoft files.
The original repository contains an MIT license. It covers this independent
implementation only. The Android side uses Samsung’s existing Link to Windows integration.

## Decision after verifying the required Samsung workflow

The target is the existing **Settings → Connected devices → Link to Windows** feature.
An early ADB experiment could communicate with Android, but did not pair with that
service. No ADB component is included in the release. Its emulator results do not
validate this client.

[Samsung documents the One UI switch](https://www.samsung.com/us/support/answer/ANS10001471/)
and the lack of an official Mac client. [Microsoft explains the account, QR and
permission flow](https://support.microsoft.com/en-us/windows/apps/phonelink/phone-link-requirements-and-setup).
The [public task continuity interface](https://learn.microsoft.com/en-us/windows/cross-device/phonelink/)
lets Android software share activity with Windows. It does not document enrollment
of macOS as a Phone Link desktop. Microsoft also publishes a
[general connected devices protocol](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-cdp/da780a95-4b15-4300-8bb9-5da11b9514ab).
That specification alone is insufficient evidence of Phone Link compatibility.

The practical route is an independent macOS endpoint. This fork uses
[Chansol Park’s MIT-licensed implementation at 71f1896](https://github.com/nnnlog/phone-link/tree/71f18964e2ab3c05eeebe4521e73f57739c5cd29).
The import preserves its Rust engine, protocol tests, Mac GUI and original license.
Microsoft’s Windows binaries and artwork are excluded. The phone keeps the built-in
Microsoft service. No replacement package, ADB, root, Windows VM or Samsung firmware
modification is involved.

## How pairing works

1. The SwiftUI sign-in window shows the registration notice before hosting Microsoft’s
   account sign-in. Proceeding through account setup registers this Mac as a Windows
   device. Registration may persist server-side even after local reset. This is an
   unofficial implementation and may stop working if the services change.
2. The engine gets the signed-in account’s device list. The picker preserves an explicit
   selection and otherwise suggests the Samsung phone, the one seen last if there are
   several. The user confirms. A phone counts as Samsung by its hardware code (SM-, or
   the SC- and SCG codes of Japanese carriers) or by “Galaxy” or “Samsung” in its name.
   This only orders the list: other phones stay selectable, and the features of any phone
   follow from the capabilities it reports, never from its model. Of all models, only the
   S26 has been tested. [Microsoft lists the phones with Link to Windows built in](https://support.microsoft.com/en-us/windows/apps/phonelink/supported-devices-for-phone-link-experiences).
3. For a new link, the app requests a pairing session. The Mac displays the service’s
   QR code, with a manual PIN path if needed. The phone completes consent. The UI
   tracks deadlines and ignores events from old sessions. An expired code requires
   a new session. The app does not synthesize a working QR code offline.
4. Once selected, the engine connects the linked phone and negotiates features.
   Account enrollment alone does not establish a working phone session. Verify a
   changing phone state and a permitted content transfer before calling it paired.

| Windows feature evidence | Implementation to inspect | Constraint |
| --- | --- | --- |
| Devices (22 assets) | gui/mac/PhoneLink/Views/SignIn, PhonePicker and Pairing, engine/src/api/phone.rs and pairing.rs | Same personal account, Microsoft service access |
| Messaging (42), Contacts (22) | engine/crates/messaging and contacts | Phone permissions and carrier/app support |
| Calling (52), Bluetooth (14) | engine/crates/calling and bluetooth | Bluetooth controls, voice stays on phone |
| PhoneNotifications (40) | engine/crates/notifications | Phone notification access and Mac permission |
| Apps (32), Remoting (20) | engine/crates/phone-apps, screen-mirroring and nano | Device capability, screen-sharing approval and network |
| Photos (27), ContentTransfer (3) | engine/crates/photos, file-transfer and phone-files | Media and file access. Finder provider depends on Mac entitlements |
| Background tasks and startup | gui/mac/PhoneLink/App and PhoneLinkKit | Keep the client running |

Counts are folder contents in one full MSIX, not indicators of implementation
coverage. See [engine design](../engine/README.md) and [Mac integration](../gui/mac/README.md)
for module boundaries, OS interfaces, persisted data and upstream differences.

## Trust and distribution

This project uses the existing enrollment flow. No user sign-in or device registration
is part of the build or offline tests. Account and phone data are sensitive. Only use
a Mac you control. Review the source before signing in. Phone content may be cached
locally and the app may request Keychain and other macOS permissions. A new bundle
identifier separates this fork from an upstream installation. Each phone starts
with power control disabled. Enabling it allows actions such as restart without
a second confirmation. This setting is local to the Mac.

Distribution uses an ad-hoc signature and includes the license and the original author’s notice. It does not
assert Apple notarization, Microsoft approval, or hardware validation.
See [Apple’s guidance](https://support.apple.com/en-us/102445).
