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
implementation only. No Microsoft code, UI assets or Android components are needed.

## Feature mapping and boundaries

[Microsoft's setup guide](https://support.microsoft.com/en-us/windows/apps/phonelink/phone-link-requirements-and-setup)
describes PC features and their device and permission dependencies. Folder counts
below come from Assets in one full package. They are supporting evidence only.

| Windows evidence | Mac implementation decision | Boundary |
| --- | --- | --- |
| Devices (22), Bluetooth (14) | Explicit selection by ADB transport, Galaxy S26 first | Independent of Link to Windows, no account sync |
| Messaging (42) | Open default SMS inbox or stage an Android SENDTO draft | Review and send in Android. No local SMS database |
| Calling (52) | Android DIAL intent | Phone handles call and audio. No Mac headset or call history integration |
| PhoneNotifications (40) | Show the Android notification shade in a controllable screen view | No notification scraping, background forwarding or Mac banners |
| Apps (32), Remoting (20) | On-demand screen frames, taps and swipes. Optional scrcpy for higher frame rates and keyboard | Protected windows can be blank. No lock-screen bypass |
| Photos (27), ContentTransfer (3) | Browse and copy shared media and files over ADB | No private app data, remote deletion or automatic library import |
| Contacts (22), AudioControl (4), Hotspot (8) | Use the phone UI as needed | No separate contact, hotspot or audio service |

## Galaxy S26 first

Samsung lists [SM-S942B as Galaxy S26](https://www.samsung.com/ie/business/smartphones/galaxy-s/galaxy-s26-black-256gb-sm-s942bzkgeub/).
Normalize the underscore in ADB model names, prefer the SM-S942 family and
retain explicit device choice. Read the actual OS release, model, battery and
frame size. Do not assume resolution, Android version or a specific messaging app.
Use [Samsung Developer options](https://www.samsung.com/us/support/answer/ANS10003430/)
and [USB mode guidance](https://www.samsung.com/us/support/answer/ANS10013049/).
Charging only can be the default on recent One UI. File transfer mode can help
diagnose the cable but does not authorize debugging. [Auto Blocker](https://www.samsung.com/us/support/answer/ANS10003636/)
can block USB commands. Respect those restrictions and managed device policies.

## Design and trust

Use native SwiftUI on macOS 14+ and a separately installed copy of Google's
[Platform Tools](https://developer.android.com/tools/releases/platform-tools).
[ADB](https://developer.android.com/tools/adb) supports host authorization, USB,
paired wireless debugging, device selection, shell, screen capture and file copy.
It grants broad access, including to other local processes using the same ADB
server. Use only a trusted personal Mac and network. Disable debugging and revoke
authorizations from Developer options when finished. Avoid legacy TCP port 5555.
For wireless use the pairing and connection ports shown by Android. They can differ.
Pairing remains in Google's tooling. No pairing data is stored by this app.

Require deliberate connection before screen capture. Keep frames in memory.
Pass serials and file transfers through Process arguments. Quote remote shell
values and pass drafts via stdin. Use [common Android intents](https://developer.android.com/guide/components/intents-common)
for drafts and dialing. Some OEM handlers ignore extras. Avoid automatic sends
and calls. Use [scrcpy](https://github.com/Genymobile/scrcpy) only on request.
Treat local executables as trusted dependencies. Release the Mac app separately
from these tools, verify the DMG and hashes and disclose signing status following
[Apple's distribution guidance](https://support.apple.com/en-us/102445).

## Verification plan

Check transport parsing, model preference, quote handling, number validation,
file boundaries, screen coordinates and error paths. Exercise real ADB actions
against an isolated Android emulator without making calls or sending messages.
Inspect the Mac UI, verify the staged executable, mount and compare the DMG,
then verify the remote tag, release and download. An emulator cannot validate
Samsung-specific permissions, cable behavior, SIM, real wireless pairing or One UI.
