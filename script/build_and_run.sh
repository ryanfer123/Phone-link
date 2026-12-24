#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
mode=${1:-run}
config=Release
action=build
args=("CARGO_BUILD_JOBS=${CARGO_BUILD_JOBS:-4}")
case "$mode" in
  --test) config=Debug; action=test ;;
  --release|--verify|run|--debug|--logs|--telemetry) ;;
  *) echo "Usage: $0 [--release|--verify|--test|--debug|--logs|--telemetry]" >&2; exit 2 ;;
esac
if [[ -n "${CARGO_HOME:-}" ]]; then args+=("CARGO_HOME=$CARGO_HOME"); fi
if [[ -n "${RUSTUP_HOME:-}" ]]; then args+=("RUSTUP_HOME=$RUSTUP_HOME"); fi
xcodebuild -project gui/mac/PhoneLink.xcodeproj -scheme PhoneLink \
    -derivedDataPath "$PWD/gui/mac/build/DerivedData" -configuration "$config" \
    -destination "platform=macOS,arch=$(uname -m)" \
    "${args[@]}" "$action"
[[ "$mode" != --test ]] || exit 0
app="$PWD/gui/mac/build/DerivedData/Build/Products/Release/PhoneLink.app"
codesign --verify --deep --strict "$app"
if [[ "$mode" == --release ]]; then
    archs=$(lipo -archs "$app/Contents/MacOS/PhoneLink")
    [[ " $archs " == *" arm64 "* && " $archs " == *" x86_64 "* ]]
    gui/mac/scripts/make-dmg.sh "$app" "$PWD/dist"
    cd dist
    version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
    dmg="PhoneLink-$version.dmg"
    shasum -a 256 "$dmg" > "$dmg.sha256"
    shasum -a 256 -c "$dmg.sha256"
    exit 0
fi
# Stop only a previous copy from this checkout.
pkill -f "^$app/Contents/MacOS/PhoneLink([[:space:]]|$)" || true
if [[ "$mode" == --debug ]]; then exec lldb -- "$app/Contents/MacOS/PhoneLink"; fi
open -n "$app"
case "$mode" in
    --verify) sleep 3; pgrep -x PhoneLink ;;
    --logs|--telemetry) /usr/bin/log stream --info --style compact --predicate 'process == "PhoneLink"' ;;
esac
