<p align="center">
  <img src="gui/mac/Design/AppIcon.png" width="96" alt="">
</p>

<h1 align="center">Phone Link for Mac</h1>

<p align="center">
  <strong>For Samsung Galaxy phones</strong> · Designed and made by <a href="https://github.com/ryanfer123">Ryan Fernandes</a><br>
  macOS 14 or later · Apple silicon and Intel
</p>

<p align="center">
  <a href="https://github.com/ryanfer123/Phone-link/releases/download/v0.9.0/PhoneLink-0.9.0.dmg"><strong>Download the DMG · 0.9.0</strong></a>
  &nbsp; · &nbsp; <a href="https://github.com/ryanfer123/Phone-link/releases/download/v0.9.0/PhoneLink-0.9.0.dmg.sha256">SHA-256</a>
  &nbsp; · &nbsp; <a href="https://github.com/ryanfer123/Phone-link/releases/latest">Latest release</a>
</p>

Use **Link to Windows** on your Samsung Galaxy phone to get notifications, reply to messages and browse photos on your Mac. No extra Android app, USB debugging or Windows PC is required.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/overview-dark.png">
    <img src="docs/overview.png" width="760" alt="Phone Link’s main window with a sample Galaxy S26: sections and phone controls on the left, and Overview with the phone, its battery and signal, shortcuts, recent messages, notifications and a missed call">
  </picture>
  <br><sub>Overview with sample data</sub>
</p>

| Shortcut | Open | What you can do |
| --- | --- | --- |
| ⌘K | Quick Find | Search messages, contacts, apps and notifications, or run a command such as Find Phone. |
| ⌘N | New Message | Write a message from any section. Choose people with the arrow keys and Return. |
| ⌘1 | Overview | Check the connection, battery, missed calls and recent activity, drop files to send, or open Phone Screen. |
| ⌘2 | Notifications | Read and search alerts, and reply when the Android app supports it. |
| ⌘3 | Messages | Open your phone’s conversations. |
| ⌘4 | Photos | Save or share recent phone images, and switch to your Drive gallery. |
| ⌘5 – ⌘7 | Calls, Contacts, Apps | Open these sections when your phone offers them. |

<p align="center">
  <img src="docs/quick-find.png" width="500" alt="Quick Find with sample results for “ma”: a conversation with Maya Chen selected, and five matching contacts below it">
  <br><sub>Quick Find with sample data</sub>
</p>

**Live now**, at the top of Overview and in the menu bar menu, shows a match your phone follows, as a scoreboard in the teams’ colors, and other live notifications with text. On macOS 27.3 or later, matches, file transfers, music and charging also show as Live Activities in the menu bar. macOS starts one only while a Phone Link window is open; it then stays when you close the window. Turn them off in **Settings → General**.

To open Quick Find from any app with ⌃⌘K, turn it on in **Settings → General**. To hear when your phone has charged, choose 80%, 90% or 100% in **Settings → Notifications**. If battery protection is on, pick a level at or below the phone’s limit.

## Connect your phone

1. **Install on the Mac.** Save the DMG and its SHA-256 file in Downloads. Run the commands below and check for `OK`. Open the DMG and drag **PhoneLink** to **Applications**. The app is ad-hoc signed and has no Apple notarization. If macOS blocks it, read [Apple’s guidance](https://support.apple.com/en-us/102445) before proceeding.

   ```sh
   cd ~/Downloads
   shasum -a 256 -c PhoneLink-0.9.0.dmg.sha256
   ```

   To update an earlier version, quit Phone Link before you replace the copy in Applications.

2. **Connect both devices** to the same trusted Wi-Fi network. On your Galaxy, turn on [Settings → Connected devices → Link to Windows](https://www.samsung.com/us/support/answer/ANS10001471/).
3. **On the Mac**, review the registration notice. **Signing in registers this Mac as a Windows device on your Microsoft account.** That entry can remain after a local reset. If you agree, use the same personal Microsoft account on both devices.
4. **Select your phone** and click **Connect**. If it’s missing, choose **Pair a New Phone** and scan the QR code with Link to Windows. Keep the code private. Allow the features you want and check for **Live** and the current battery level in Overview.

<details>
<summary>See the Galaxy setup screen</summary>

<img src="docs/galaxy-setup.png" width="416" alt="Galaxy S26 setup view with Wi-Fi, Link to Windows and account instructions">

</details>

## Get phone notifications on your Mac

1. Open **Notifications** in Phone Link. If prompted, choose **Send Request to Phone** and grant Link to Windows notification access on the Galaxy.
2. In **Phone Link → Settings → Notifications**, turn on **Show notifications from my phone**. Under **Delivery checks**, follow the advice if something is off. Choose **Banners and List** for the apps you want alerts from.
3. Leave Phone Link running in the background. Wait for a **new notification** from an unmuted app on the Galaxy. Check both the Mac banner and the Notifications list.

**Test Mac Alert** only checks local delivery on your Mac. If a phone alert reaches the list but no banner appears, check Focus, macOS notification settings and the app’s pause controls. **Clear All** also clears unpinned notifications on your phone.

<details>
<summary>See the delivery checks</summary>

<img src="docs/delivery-checks.png" width="640" alt="Example showing a successful Mac test with Link to Windows access still off">

In this example the Mac test succeeded, but Link to Windows still needs permission on the phone. See [Android notification access](https://support.microsoft.com/en-us/windows/apps/phonelink/troubleshooting-notifications-in-the-phone-link) and [Focus settings on Mac](https://support.apple.com/guide/mac-help/mchl613dc43f/mac).

</details>

## View photos in Google Drive

Connect one account in [Google Drive for desktop](https://support.google.com/drive/answer/12178485?hl=en) and choose streaming. Open **Photos → Sync New Photos**. While Phone Link is running and connected, it copies new images available in the phone’s recent gallery to a per-phone folder under **My Drive → Phone Link → Photos**.

<p align="center">
  <img src="docs/drive-gallery.png" width="620" alt="Dark mode Drive gallery with photos grouped by month and a thumbnail size slider">
  <br><sub>Google Drive gallery with sample illustrations</sub>
</p>

- **Browse** in the Google Drive tab. Use the [filmstrip](docs/drive-viewer.png) or arrow keys to change photos. Double-click to zoom and press Escape to return.
- **Add older photos** by selecting them in the Phone tab and choosing **Add to Drive**.
- **Stop Sync** turns off automatic copies. Deleting a photo on one side leaves the other copy intact.

The gallery reads from Drive without creating a second photo library. [Drive may cache streamed files](https://support.google.com/drive/answer/13470231?hl=en). The phone view can keep thumbnails and previews locally. Shared images can include screenshots and embedded location data. Photos outside the recent gallery can be missed.

## Move files between devices

| Direction | How |
| --- | --- |
| Mac → Galaxy | In **Overview**, click **Choose Files** or drop files on **Send to phone**. Or right-click files in the Finder and choose **Services → Send to Phone**. |
| Galaxy → Drive | In **Settings → Files**, choose **Change → Use Google Drive** for new transfers to **My Drive → Phone Link**, or **Change → Choose Folder…** for a different folder. This setting is separate from photo sync. |
| Browse the Mac from Samsung My Files | In **Overview**, choose **Start Sharing** and follow the [read-only SFTP guide](docs/HomeShare.md). |

**Share only on trusted Wi-Fi.** Anyone on the local network with the temporary password could connect first and download readable files across your home folder, including hidden files. Pairing alone does not authenticate this separate connection. Sharing is off by default and stops after 15 minutes or when you leave Overview.

## Compatibility and privacy

Phone Link is made for Samsung phones with One UI and Link to Windows built in. Microsoft lists [the models that have it](https://support.microsoft.com/en-us/windows/apps/phonelink/supported-devices-for-phone-link-experiences), which include most Galaxy S phones since the S9. What each phone offers varies, and the app shows only what yours reports. **Only the Galaxy S26 has been tested**; if you use another model, please [report how it goes](https://github.com/ryanfer123/Phone-link/issues). Phones from other makers aren’t supported yet.

0.9.0 was tried with a paired Galaxy S26: it connected, and Overview showed the phone’s data and a real upcoming match. A match in play hasn’t been seen yet. Settings was last tried in 0.8.4, and the message list, contacts, photos and apps in 0.8.3. Sending messages, calls and sending files were not part of any of these tests. Fresh QR enrollment has only been tested in simulation. See the [test report](docs/Verification.md) for hardware coverage and remaining checks.

- Phone permissions and service support determine whether clipboard sharing, contacts, apps and screen mirroring are available. Bluetooth call controls leave audio on the phone or headset. Finder integration is unverified. This build lacks provisioning for the Mac webcam extension.
- Use a trusted Mac. The app uses the login Keychain and local stores for synced content. After an update, macOS may ask again for permission to use the Keychain, and the app can stay at “Connecting to your phone…” until you answer. Review diagnostics in **Settings → Advanced** before sharing them. Remote power controls are off for new phones. Enabling them lets the phone lock, sleep, restart or shut down this Mac without another prompt.
- This independent client has no Microsoft or Samsung endorsement. Service changes can affect sign-in and pairing. If you see an unexpected account warning, stop and check the account before continuing.

<details>
<summary><strong>Build and test from source</strong></summary>

Install full Xcode 27.3 or later, Go 1.26 or later and stable Rust 1.89 or later via rustup.

```sh
rustup target add aarch64-apple-darwin x86_64-apple-darwin
(cd engine && cargo test --workspace --locked)
./script/build_and_run.sh --test
./script/build_and_run.sh --release
```

Find the universal DMG and checksum in `dist/`. Run `./script/build_and_run.sh` without flags to build and launch the app.

[Mac architecture](gui/mac/README.md) · [Protocol engine](engine/README.md) · [Compatibility study](docs/Compatibility.md) · [Build recipes](justfile)

</details>

## About this edition

Open **Phone Link → About Phone Link** to check the installed version, view licenses or report an issue.

<img src="docs/about.png" width="340" alt="About Phone Link for Mac, designed and made by Ryan Fernandes">

## License and credits

This edition is released under the [MIT license](LICENSE).

It’s built on [nnnlog/phone-link](https://github.com/nnnlog/phone-link/tree/71f18964e2ab3c05eeebe4521e73f57739c5cd29) by **Chansol Park (nlog)**, whose code is also under the MIT license. Keep this notice in copies of the project:

<details>
<summary>Original copyright and license notice</summary>

<!-- credits:start (gui/mac/scripts/make-dmg.sh copies this notice into the disk image) -->
```text
MIT License

Copyright (c) 2026 Chansol Park (nlog)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
<!-- credits:end -->

</details>
