# Verification for 0.6.1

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

## Physical acceptance checks still needed

There was no physical Galaxy S26 connected for the release. An Android emulator used for an earlier ADB experiment did not test the Link to Windows implementation. A successful offline test does not establish live account or Samsung compatibility.

- Review the registration notice on a personal Mac. Sign in using the account used by the S26. Confirm a previously linked handset appears, or pair a new one from the Samsung settings screen.
- Verify the Mac sees the correct model. Change the charging state and compare the phone and Mac indicators.
- Grant only desired permissions. Test one non-sensitive notification, a photo, and file transfer in each direction. Check names and bytes.
- Check messages and Bluetooth call controls only with a willing recipient. Audio is expected on the phone or its headset.
- Approve phone screen sharing, verify input, lock the Mac, then unlock and check reconnection. Confirm power control remains off unless explicitly enabled.
- Check Intel execution and Gatekeeper on another Mac. Finder integration is unverified. The webcam extension requires additional Apple provisioning.
