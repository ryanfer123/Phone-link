# Verification for 0.6.2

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
