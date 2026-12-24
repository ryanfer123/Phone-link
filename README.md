# Phone Link for Mac · Galaxy S26 edition

Use **Settings → Connected devices → Link to Windows** on your Samsung Galaxy S26 to connect to a Mac. This independent macOS client uses Microsoft account pairing. You can leave Developer options and USB debugging off.

[Download the universal DMG](https://github.com/ryanfer123/Phone-link/releases/latest) · [Compatibility study](docs/Compatibility.md) · [Test report](docs/Verification.md)

> This is a community fork of [Chansol Park’s Phone Link](https://github.com/nnnlog/phone-link/tree/71f18964e2ab3c05eeebe4521e73f57739c5cd29). Microsoft and Samsung do not support this client. Reconnection and live battery updates were verified with an already paired Galaxy S26. Initial QR pairing was tested only in simulation. Microsoft service changes may affect sign-in or pairing.

<img src="docs/galaxy-setup.png" width="416" alt="Galaxy S26 setup view rendered on macOS, showing Wi-Fi, Link to Windows, and account instructions">

## Connect your phone

1. Download the DMG and its SHA-256 file to the same folder. Check the download with the command below, open the image and drag **PhoneLink** into **Applications**. Requires macOS 14 or newer. This build is ad-hoc signed and unnotarized. If macOS blocks it, review [Apple’s guidance](https://support.apple.com/en-us/102445) before deciding whether to open it.
2. Put both devices on the same trusted Wi-Fi network. Open [Link to Windows on your Galaxy](https://www.samsung.com/us/support/answer/ANS10001471/) and turn it on.
3. Open Phone Link on the Mac. **Signing in registers your Mac as a Windows device with Microsoft.** This registration can remain on your account after a local reset. Only continue if you accept this. Use the same personal Microsoft account on both devices.
4. Select your S26 and click **Connect**. If it is missing, choose **Pair a New Phone** or use the QR screen that appears automatically. Scan the code in Link to Windows and follow the prompts. Keep codes private.
5. Allow the features you want. Confirm the Mac shows the phone’s current battery level. Try opening a recent photo or receiving a non-sensitive notification. Keep the app running to stay connected.

```sh
cd ~/Downloads
shasum -a 256 -c PhoneLink-0.6.2.dmg.sha256
```

## Receive files in Google Drive

Install and sign into [Google Drive for desktop](https://support.google.com/drive/answer/12178485?hl=en). In **Phone Link → Settings → Files**, click **Use Google Drive** to save new incoming transfers from the selected phone to **My Drive → Phone Link**. With multiple accounts or another mount location, click **Change** and select a folder in Finder. Overview shows the current destination and offers **Open Folder**. Choose a local folder with **Change** to switch back.

Drive for desktop syncs files in this folder. The app leaves existing downloads alone and does not upload the rest of your home directory. Microsoft sign-in still handles Link to Windows. This fork implements direct file transfer and does not advertise Windows’ OneDrive transfer capability.

## Browse this Mac from your phone

Select **Overview** to check the session, battery and phone status. The picture below uses sample data.

<img src="docs/overview.png" width="560" alt="Overview with a sample Galaxy S26, live status, battery ring and both file transfer controls">

For a single transfer, click **Choose Files**. To browse your home folder from the Galaxy, click **Start Sharing** and follow the [Samsung My Files setup guide](docs/HomeShare.md). This uses a separate read-only SFTP connection. The first local client with the temporary password can download private and hidden files in your accessible home folder. Sharing is off by default and stops after 15 minutes or when you leave Overview.

## What to expect

The client implements notifications and replies, messages, contacts, photos, file transfers, app and screen mirroring, clipboard sharing and Bluetooth call controls. The available set depends on phone permissions, service behavior, and OS support. Voice stays on the phone or its headset. This build lacks the provisioning profile needed for the Mac webcam extension. Finder integration is unverified.

The S26 picker prioritizes SM-S942 models and matching names while preserving a prior selection. If multiple S26 devices match, choose one explicitly. Remote power actions are off for new phones. Enabling them in Settings allows the phone to lock, sleep, restart or shut down your Mac without a second prompt.

The app uses a Microsoft sign-in page inside a WebKit window, the Mac login Keychain and local stores for synced content. Use a trusted Mac. This fork has its own bundle identifier and update source. Settings → Advanced shows device registration and diagnostic logs. Review any logs before sharing.

## Troubleshooting

- **Missing phone** — Verify the account on both devices, then click **Check Again**. If another phone appears, choose **Pair a New Phone**.
- **Expired QR or PIN** — Request a new code in the app or choose **Pair Manually**. Never post a code or sign-in screenshot.
- **Connected but missing content** — Check the phone’s Link to Windows permissions, Mac notification settings and local network access. Bluetooth is needed for calls. Screen sharing needs phone approval.
- **Sign-in blocked** — Stop if Microsoft presents an unexpected account or device warning. Report the non-sensitive error text and OS versions. Resetting registration may leave the old device entry on the account.

## Build and test

Use full Xcode 26 or later, Go 1.26 or later and stable Rust installed with rustup. The build uses the pinned Cargo lockfile. No Windows bundle is needed.

```sh
rustup target add aarch64-apple-darwin x86_64-apple-darwin
(cd engine && cargo test --workspace --locked)
./script/build_and_run.sh --test
./script/build_and_run.sh --release
```

The release script writes a universal DMG and checksum under `dist/`. Running the script without a flag builds and opens the app. Additional recipes are in [justfile](justfile). See [Mac architecture](gui/mac/README.md), [protocol engine](engine/README.md) and [the Windows package study](docs/Compatibility.md).

## Attribution

The Rust engine and macOS app were imported at [71f1896](https://github.com/nnnlog/phone-link/commit/71f18964e2ab3c05eeebe4521e73f57739c5cd29) under the [upstream MIT license](LICENSE.upstream). The [repository license](LICENSE) applies to the fork’s additions. The fork includes Galaxy onboarding, device preference logic, opt-in power controls, tests and packaging changes. Microsoft, Windows and Samsung trademarks belong to their respective owners.
