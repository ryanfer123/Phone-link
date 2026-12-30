# Verification for 0.9.0

## What changed

0.9.0 shows what is live on the phone. Overview has a Live now part with a scoreboard for matches the phone follows, and with its other live notifications. On macOS 27.3 or later, matches, file transfers, music and charging also appear in the menu bar as Live Activities. Setup and the phone list accept other Samsung Galaxy phones, not only the S26. The Rust engine now passes on which group a notification belongs to and whether it is a live one.

## Test results

Build 23 passed all 632 Swift tests across 71 suites. That is 25 more than 0.8.4, and the new ones cover reading scores, minutes and chances of winning, pairing Samsung’s blank cards with their match, team colors, the size of album covers, and choosing a Galaxy phone. All 1,984 Rust tests passed and one was skipped. Every new string has a Korean translation.

The universal release passed the SHA-256 check, read-only mount, strict ad-hoc signature verification, both architecture checks and the license checks. The DMG is 42,546,176 bytes with SHA-256 `933b90d64fc81b8dc1999f1aba7ddb9f8d11419dddb3b798ebfeb693458d4bd2`. It has no Apple notarization.

## Visual review

Compared SwiftUI renders of Live now with synthetic data: before and during a match, one and two matches, long team names, light, dark, Korean and the smallest window size. Every Live Activity was compared in its short, shortest and full form, outside the menu bar.

## Device observations

The installed 0.9.0 connected to a previously paired physical S26 within five seconds. Overview showed a real upcoming match with its teams, competition and chance of winning. macOS started the Live Activity extension and drew the match without an error.

## Not verified

- A real match in play: the score, the match clock and the animation after a goal.
- How Live Activities look in the menu bar itself, and those for transfers, music and charging with a physical phone.
- Any phone other than the Galaxy S26.
- Whether a Live Activity stays after Phone Link’s window is closed.
- Live now with VoiceOver.
- Sending messages and replies, calls, dismissing notifications, saving photos and sending files with a physical phone.
- Running on macOS 14, on an Intel Mac, and fresh QR enrollment.

After an update, macOS can keep drawing the menu bar with the old version until the Mac restarts.

## Prior release 0.8.4

## What changed

0.8.4 changes the Settings window: a sidebar replaces the row of tabs, texts are shorter, related settings share a row, and the delivery checks lead with one status line. Settings that are seldom needed are folded away. The Rust engine source is the same as in 0.6.3.

## Test results

Build 22 passed all 607 Swift tests across 69 suites, the same number as 0.8.3. None of them covers the look of Settings. Every new string has a Korean translation. The Rust tests were not run again, because the engine source did not change.

The universal release passed the SHA-256 check, read-only mount, strict ad-hoc signature verification, both architecture checks and the license checks. The DMG is 41,877,504 bytes with SHA-256 `0a07569b3a99ccb1e7b618a79ee020f571a804135258a963bca586210efe7b46`. It has no Apple notarization.

## Visual review

Compared SwiftUI renders of every Settings page in light, dark and Korean, with the engine stopped and with Mac banners off, with synthetic data. The documentation images use synthetic data and contain no personal content.

## Device observations

The installed 0.8.4 connected to a previously paired physical S26. macOS first asked for permission to use the login Keychain, and the app stayed at “Connecting to your phone…” until that was answered. Every Settings page was opened in the running app, along with both folded parts. No setting was changed.

## Not verified

- Changing settings in the redesigned window with a physical phone, sending a test alert, pairing, unlinking and signing out.
- Messages, Calls, Contacts, Photos and Apps with a physical phone in this version. Their code is unchanged since 0.8.3.
- Sending messages and replies, calls, dismissing notifications, saving photos and sending files with a physical phone.
- Keyboard movement in the Settings sidebar, drag and drop, the file picker, tooltips and VoiceOver speech in the running app.
- Running on macOS 14, including scrolling in Messages, which uses separate code from macOS 15 and later. That code was compiled but not run.
- Fresh QR enrollment and running on an Intel Mac.

## Prior release 0.8.3

## What changed

0.8.3 changes the Mac app’s design only: Messages, Calls, Contacts, Photos and Apps now follow the Notifications section. It also fixes a selected missed call, whose red text was hard to read on blue, and the alignment of addresses in Contacts. The Rust engine source is the same as in 0.6.3.

## Test results

Build 21 passed all 607 Swift tests across 69 suites, the same number as 0.8.2. There are no new strings. The Rust tests were not run again, because the engine source did not change.

The universal release passed the SHA-256 check, read-only mount, strict ad-hoc signature verification, both architecture checks and the license checks. The DMG is 41,852,928 bytes with SHA-256 `6f452a2b603c827bb2f6041e184846c138f86bc44435360bbb87071a0fc04d91`. It has no Apple notarization.

## Visual review

Compared SwiftUI renders of the changed sections with synthetic data: light, dark, the smallest window size, long names, search, a new message, a conversation that takes no replies, and Bluetooth off. Calls, Contacts and a group conversation were also compared in Korean. The documentation images use synthetic data and contain no personal content.

## Device observations

The installed 0.8.3 connected to a previously paired physical S26 within about a minute of opening, after first showing it as offline. Overview, the message list, one conversation, a contact, the photo grid and Apps showed the phone’s own data.

## Not verified

- Calls and group conversations with a physical phone.
- Dragging apps into Favorites.
- The phone controls, file drop and home folder sharing redesigned in 0.8.2 with a physical phone.
- Sending messages and replies, calls, dismissing notifications, saving photos and sending files with a physical phone.
- Drag and drop, the file picker, tooltips and VoiceOver speech in the running app.
- Scrolling in Messages on macOS 14, which uses separate code from macOS 15 and later. That code was compiled but not run.
- Fresh QR enrollment and running on an Intel Mac.

## Prior release 0.8.2

## What changed

0.8.2 changes the Mac app’s design only: the sidebar, the battery in Overview, Overview’s Files and the Notifications section. The Rust engine source is the same as in 0.6.3.

## Test results

Build 20 passed all 607 Swift tests across 69 suites, the same number as 0.8.1. Every new string has a Korean translation. The Rust tests were not run again, because the engine source did not change.

The universal release passed the SHA-256 check, read-only mount, strict ad-hoc signature verification, both architecture checks and the license checks. The DMG is 41,805,312 bytes with SHA-256 `9ae6415dcdd84d43fd33165266304fed9b3878b107783960c304d01c298ff814`. It has no Apple notarization.

## Visual review

Compared SwiftUI renders of Overview and Notifications in light and dark, at the smallest window size, with long names, offline, in Korean, while a file is sent and music plays, and while the home folder is shared, with synthetic data. The documentation images use the same data and contain no personal content.

## Device observations

The installed 0.8.2 connected to a previously paired physical S26 within five seconds and showed live battery updates. The sidebar, Overview and its Files, and the notification list showed the phone’s own data. A chat notification was opened in an earlier build of 0.8.2, and its buttons were made smaller after that.

## Not verified

- The redesigned phone controls, file drop and home folder sharing with a physical phone.
- Sending messages and replies, calls, dismissing notifications, saving photos and sending files with a physical phone.
- Drag and drop, the file picker, tooltips and VoiceOver speech in the running app.
- Scrolling in Messages on macOS 14, which uses separate code from macOS 15 and later. That code was compiled but not run.
- Fresh QR enrollment and running on an Intel Mac.

## Prior release 0.8.1

## What changed

0.8.1 changes the Mac app only: the phone panel and the cards at the top of Overview, which rows Recent keeps, and repeated contacts in a new message. The Rust engine source is the same as in 0.6.3.

## Test results

Build 19 passed all 607 Swift tests across 69 suites. 0.8.0 had 602. The Rust tests were not run again, because the engine source did not change.

The universal release passed the SHA-256 check, read-only mount, strict ad-hoc signature verification, both architecture checks and the license checks. The DMG is 41,734,144 bytes with SHA-256 `d8706637d764ce3f46a0d8bcf48c3d845a6a0328c2a5a01f84134eafe03ef4b9`. It has no Apple notarization.

## Visual review

Compared SwiftUI renders of Overview in light and dark, at the smallest window size, with a long phone name, empty, offline and with all features off, with synthetic data. The documentation images use the same data and contain no personal content.

## Device observations

The installed 0.8.0 and 0.8.1 each connected to a previously paired physical S26 within five seconds and showed live battery updates.

- 0.8.0: the unsent draft label, contact suggestions with the arrow keys, selecting photos with Shift, the photo preview, photos in a real Google Drive folder, Quick Find, Notifications, Apps and Reconnect worked.
- 0.8.0 left the missed calls and unread messages out of Recent when five notifications were newer, and listed contacts saved twice with the same number two times. In 0.8.1, Recent showed both, and each contact showed once.
- 0.8.1: the panel showed the phone’s own wallpaper, the carrier and the signal, and the cards showed its newest photos and the apps waiting.

## Not verified

- Sending messages and replies, calls, dismissing notifications, saving photos and sending files with a physical phone.
- Drag and drop, the file picker, tooltips and VoiceOver speech in the running app.
- Scrolling in Messages on macOS 14, which uses separate code from macOS 15 and later. That code was compiled but not run.
- Fresh QR enrollment and running on an Intel Mac.

## Prior release 0.8.0

## What changed

0.8.0 changes the Mac app only: messages, calls, connection advice, Overview, the menu bar, sending files, notifications, photos, Settings and the update window. The Rust engine source is the same as in 0.6.3. The original author’s notice is now `Credits.txt` in the disk image and the [License and credits](../README.md#license-and-credits) section of the README.

## Test results

Build 18 passed all 602 Swift tests across 69 suites. 0.7.0 had 527. Every new string has a Korean translation. The Rust tests were not run again, because the engine source did not change.

The universal release passed the SHA-256 check, read-only mount, strict ad-hoc signature verification, both architecture checks and the license checks. The DMG is 41,620,480 bytes with SHA-256 `10813957e78819ba7e3f6f8c791c379667f46ba58e1ee85b2a739da5e7e61c17`. It has no Apple notarization.

## Visual review

Compared SwiftUI renders of the main window, Settings, sending and updating before and after the changes, in light and dark, with synthetic data. The documentation images use the same data and contain no personal content.

## Not verified

- Anything in 0.8.0 on a physical phone, including replies, saving photos, sending files and reconnecting. Tests cover the rules behind them.
- Google Drive changes with a real Drive folder.
- Drag and drop, the file picker, tooltips and VoiceOver speech in the running app.
- Scrolling in Messages on macOS 14, which uses separate code from macOS 15 and later. That code was compiled but not run.
- Fresh QR enrollment and running on an Intel Mac.

## Prior release 0.7.0

## What changed

0.7.0 changes the Mac app only: Quick Find, recent activity in Overview, search in Notifications, the Finder service Send to Phone and an optional alert when the phone has charged. The Rust engine source is the same as in 0.6.3.

## Test results

Build 17 passed all 527 Swift tests across 64 suites, 30 of them new. The string check found a Korean translation for every entry. The offline Rust workspace run passed all 1,983 tests. One diagnostic is ignored by design.

The universal release passed the SHA-256 check, read-only mount, strict ad-hoc signature verification, both architecture checks and the license checks. The installed app matched the release build. The DMG is 41,138,688 bytes with SHA-256 `8ac50c03556923509e0548a8fb73be9ea8ab5aa523fb7ceab109a055a09820bb`. It has no Apple notarization.

## Device observations

The installed build reconnected to a previously paired physical S26 within eight seconds, and live battery updates arrived. Link to Windows reported notification access on, and macOS reported notification permission and banners on.

- Overview listed real recent notifications from the phone, including new ones.
- Quick Find opened in the installed app and returned matching commands and phone apps for a search.
- The Finder service was registered for the installed app. Two small text files were sent through it from a script. After each send the phone reported one new file, and the app logged no error. The files were not opened on the phone.

The first device run showed the battery level saved from the last connection for about three seconds before the live one. The charge alert now ignores the charging state of such a saved reading, and tests cover it.

## Not verified

- The charge alert on a physical phone. Tests cover its rules.
- Choosing Send to Phone from the Finder’s own menu. The service was called directly.
- The optional ⌃⌘K shortcut in the installed app. An isolated harness registered and released it.
- Fresh QR enrollment and running on an Intel Mac.

## Visual review

Inspected SwiftUI renders of Overview and Quick Find with synthetic data in light and dark, including the offline, empty and no-results states. The documentation images use the same synthetic data and contain no personal content.

## Prior release 0.6.3

## Security and storage

- Verified the Go helper modules and ran Go vet, the race detector and a read-only SFTP test with a temporary home. Checks cover a wrong login, shell requests, traversal, symlinks, a pipe, mutations and allowed downloads. The real Mac home was never shared by the tests.
- Updated the Rust lockfile, including RSA 0.10.0, SQLite bindings 0.39.1, Tokio 1.55.0, URL 2.5.9 and serde_json 1.0.157. Signing, verification and key import use the library APIs. The workspace now requires Rust 1.89 or later.
- Disabled an unused Postcard default feature that pulled in heapless 0.7 through the phone-number parser. See [source, digest and scope](../engine/vendor/README.md). Postcard’s original MIT notice is also in the installer.
- Compared the registry versions in Cargo.lock with the crates.io OSV snapshot using a local version-range check. One maintenance notice remains, [RUSTSEC-2026-0374](https://rustsec.org/advisories/RUSTSEC-2026-0374.html) for basic-toml 0.1.10. Cargo’s dependency tree shows it under the optional UniFFI generator through Askama. It is absent from the normal app dependency tree. The Go vulnerability checker reported no findings for HomeShare. These checks are limited to published advisories, the tested dependency graph and a point in time.
- Reviewed the publication set for machine paths, personal account identifiers, accidentally included diagnostic files and common credential formats. The review covered the release changes only.
- Photo sync requests a specific image from the selected phone and checks its version and access before and after transfer. The Rust test verifies that the sync response does not populate the full-image database. The separate Phone view can still cache thumbnails and previews. Drive for desktop can cache streamed files.
- A local macOS harness generated JPEG, PNG and HEIC samples in temporary directories. Each round trip preserved the bytes, decoded a thumbnail and rejected a replacement symlink for reading and writing. The album uses directory-relative file operations, exclusive writes and no-follow opens. Originals are limited to 128 MiB and 220 megapixels. Files are published only after a complete write.
- The release diagnostic reads state without changing permissions or upload preferences. An optional local test alert has a distinct identifier and cannot count as a phone delivery.

## Visual review

Inspected native SwiftUI previews using synthetic inputs. Reviewed connected and offline Overview, the empty album, the monthly grid, the viewer and filmstrip, notification diagnostics and the About panel. No personal photo or notification content appears in the documentation. These renders cover selected states and do not prove the behavior of every installed window.

## Test results and device observations

The final offline Rust workspace run passed 1,983 tests. One tap-dump diagnostic was ignored. An earlier run caught a timing issue in a wake-up test. The test now waits for the disabled-phone check and the wake completion in the same timeout. Three additional isolated runs of the same regression passed. Three additional isolated runs of the same regression passed.

Build 15 was installed and reconnected to a previously paired physical S26. Live battery updates arrived. The Drive album was created and both the album and the per-phone folder were confirmed online. No actual phone image upload was observed. macOS reported notification permission and banners enabled later in the run. Link to Windows still reported no notification access and the session subsequently disconnected. No end-to-end phone alert was confirmed.

Build 16 passed all 497 Swift tests across 60 suites. The universal release passed the SHA-256 check, read-only mount, strict ad-hoc signature verification, both architecture checks and license comparisons. The mounted app matched the release build. The packaged helper completed a synthetic download, denied a write, exited when its parent pipe closed and denied further access. The DMG is 40,867,840 bytes with SHA-256 `f7a502be13f0720793ae3749c1a201580e03df1ba1f5a6d8d599c7ec007292ec`. It has no Apple notarization. Fresh QR enrollment and Intel execution remain unverified.

The installed build 16 matched the verified release and reconnected to the paired S26. The app received live device status, restored the Drive sync preference and found the album. Both macOS banner settings and the delivered Mac-only test were confirmed. The phone still reported notification access off at test time. This confirms local delivery only. A fresh phone notification and a photo arriving in Drive remain live acceptance checks.

## Prior release 0.6.2

## Installed release, build 14

The installed Apple silicon build reconnected to a previously paired physical Galaxy S26 through Link to Windows. The diagnostic reported a connected session and status within seven seconds, then observed battery changes and a live connection at the end of the two-minute run. This validates reconnection and phone status. Initial QR enrollment was simulated only.

The diagnostic checks availability without printing content or account identifiers. Populated lists may include cached items. A control being offered does not establish that a file transferred, a call connected or an app launched. Empty lists do not establish a failed sync. Interactive acceptance checks remain below.

Google Drive for desktop was selected for incoming transfers. The app read back the selected destination and the new Phone Link folder appeared online. Actual transfer from Samsung into Drive remains unverified. There was no change to Microsoft enrollment.

| Check | Result |
| --- | --- |
| Rust workspace, offline | 1,982 passed, 1 diagnostic ignored |
| Swift tests | 495 passed in 59 suites |
| SFTP read-only and packaged helper tests | Both passed twice with the race detector and a synthetic home directory |
| Distribution | SHA-256, read-only disk mount, metadata, both licenses and helper notices, strict ad-hoc signature checks and arm64/x86_64 slices for the app and helper passed |
| UI | Inspected connected, disconnected and active sharing SwiftUI renders with synthetic data |

The Drive tests compare canonical paths because macOS can return both /var and /private/var for one directory. The installed SFTP test initially hit its 12-second process deadline. After increasing the test deadline, two consecutive runs downloaded the sample, rejected writes and lost access on parent disconnect. The session duration remains 15 minutes. See [SFTP test commands](HomeShare.md).

The 39,890,432-byte image has SHA-256 `eb49a84a4a2c1b7d3bdf1287eff5bfe3d361a8e520a2ada499e4ea1a06d3b5ca`. The installed app was copied from the verified release build. Intel execution, a fresh phone enrollment, the Samsung My Files client, call audio and the webcam extension were not tested on hardware.

## Prior release 0.6.1

## Source and scope

The initial import matches all 1,087 Git tree entries under `engine/`, `gui/mac/` and `justfile` from upstream revision 71f18964e2ab3c05eeebe4521e73f57739c5cd29. The upstream license was also compared byte for byte. Later commits contain the changes for this fork. No Microsoft application bundle or extracted Windows module is included.

The build host is an Apple silicon Mac running macOS 27.4. Rust 1.100.1 was installed in a local build directory. The launch screen was rendered separately in light and dark mode using the actual SwiftUI view and inspected at its 520 × 600 point size. The Korean string catalog checks passed. The Rust module layering and constant log message checks passed.

## Engine tests

The final offline Rust workspace suite passed **1,982 tests** with **0 failures**. One diagnostic trace printer is explicitly ignored upstream. The suite includes 19 account pairing tests and simulated end-to-end sessions with a scripted phone and local services. It exercises QR pairing, manual PIN, expiry, mismatched accounts, device list refresh and receipt of feature traffic. The suite uses no real Microsoft account.

The first run exposed two issues.

1. The expected configuration contained a machine-specific temporary directory. The check now normalizes the system temporary prefix and continues to compare the actual leaf directory.
2. A disconnect on Mac lock timed out in two of three isolated runs before the fix. A stop that skips its own acknowledgement could queue behind an earlier fragment waiting for a silent phone. The sender now interrupts that wait for the lock stop and serves it first. The new paused-clock regression test verifies cancellation, prompt completion and normal acknowledgements afterward. The original lock test then passed **10 out of 10** isolated reruns in addition to the full suite.

To reproduce with rustup and Xcode installed, run from the checkout.

```sh
(cd engine && cargo test --locked --workspace --no-fail-fast -- --test-threads=4)
python3 -I engine/scripts/layers.py
python3 -I engine/scripts/log_calls.py
gui/mac/scripts/check-strings.sh
```

## Mac app and release image

Xcode reported **492 tests across 57 suites passed** on Apple silicon using the Debug app and release Rust engine. Together with the engine suite, **2,474 tests passed**. The Release app launched on the build Mac and displayed the setup interface. Testing stopped before Microsoft sign-in.

The universal release was built separately from the test run. Run these steps sequentially because both Xcode builds can update the same engine library.

```sh
xcodebuild -project gui/mac/PhoneLink.xcodeproj -scheme PhoneLink -configuration Debug \
  -derivedDataPath "$PWD/gui/mac/build/TestDerivedData" -destination platform=macOS,arch=arm64 \
  ENGINE_PROFILE=release CARGO_BUILD_JOBS=3 -jobs 3 test
./script/build_and_run.sh --release
./script/verify-dmg.sh dist/PhoneLink-0.6.1.dmg
```

The local DMG passed SHA-256 and disk image verification. The verification script mounted it read-only, checked the application identifier, version, update repository, Applications link and license files, verified the ad-hoc signature and confirmed both arm64 and x86_64 slices. These checks do not establish notarization or Intel runtime behavior.

The release image `PhoneLink-0.6.1.dmg` is 35,443,200 bytes. Its SHA-256 is `18a64231c02bd3400944c980cd46c71ca0ac7ad75c46f40880398ce65989e95f`. The digest identifies this particular image. Rebuilding can produce different bytes.

## Physical acceptance checklist

There was no physical Galaxy S26 connected for the earlier 0.6.1 release. An Android emulator used for an earlier ADB experiment did not test the Link to Windows implementation. A successful offline test does not establish live account or Samsung compatibility.

- Review the registration notice on a personal Mac. Sign in using the account used by the S26. Confirm a previously linked handset appears, or pair a new one from the Samsung settings screen.
- Verify the Mac sees the correct model. Change the charging state and compare the phone and Mac indicators.
- Grant only desired permissions. Test one non-sensitive notification, a photo, and file transfer in each direction. Check names and bytes.
- Check messages and Bluetooth call controls only with a willing recipient. Audio is expected on the phone or its headset.
- Approve phone screen sharing, verify input, lock the Mac, then unlock and check reconnection. Confirm power control remains off unless explicitly enabled.
- Check Intel execution and Gatekeeper on another Mac. Finder integration is unverified. The webcam extension requires additional Apple provisioning.
