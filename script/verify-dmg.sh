#!/bin/bash
# Verify a local download or the image just built. This never opens an app.
set -euo pipefail
if [[ $# -ne 1 ]]; then echo "Usage: $0 /path/to/PhoneLink-X.Y.Z.dmg" >&2; exit 2; fi
cd "$(dirname "$1")"
file=$(basename "$1")
version=${file#PhoneLink-}
version=${version%.dmg}
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 2
expected=$(awk 'NR==1 {print $1}' "$file.sha256")
[[ "$expected" =~ ^[a-f0-9]{64}$ ]] || exit 2
printf '%s  %s\n' "$expected" "$file" | shasum -a 256 -c -
hdiutil verify -quiet "$file"
mount=$(mktemp -d)
trap 'hdiutil detach "$mount" -quiet || true; rmdir "$mount" 2>/dev/null || true' EXIT
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$mount" "$file"
app="$mount/PhoneLink.app"
plist="$app/Contents/Info.plist"
read_plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$plist"; }
[[ "$(read_plist CFBundleIdentifier)" == "io.github.ryanfer123.PhoneLink" ]]
[[ "$(read_plist CFBundleShortVersionString)" == "$version" ]]
[[ "$(read_plist PhoneLinkUpdateRepository)" == "ryanfer123/Phone-link" ]]
[[ "$(readlink "$mount/Applications")" == /Applications ]]
for item in 'License.txt' 'Start Here.txt'; do test -s "$mount/$item"; done
# The original author's notice: Credits.txt, or a file of its own up to 0.7.0.
credits="$mount/Credits.txt"
[ -e "$credits" ] || credits="$mount/License - upstream.txt"
grep -q '^Copyright (c) 2026 Chansol Park' "$credits"
grep -q '^Permission is hereby granted' "$credits"
codesign --verify --deep --strict --all-architectures --verbose=2 "$app"
archs=$(lipo -archs "$app/Contents/MacOS/PhoneLink")
[[ " $archs " == *" arm64 "* && " $archs " == *" x86_64 "* ]]
if [[ "$version" != 0.6.1 && "$version" != 0.6.2 ]]; then
    test -s "$mount/License - Postcard.txt"
fi
if [[ "$version" != 0.6.1 ]]; then
    helper="$app/Contents/Helpers/PhoneLinkHome"
    test -x "$helper"
    test -s "$app/Contents/Resources/HomeShare-Licenses.txt"
    codesign --verify --strict --all-architectures "$helper"
    slices=$(lipo -archs "$helper")
    [[ " $slices " == *" arm64 "* && " $slices " == *" x86_64 "* ]]
fi
echo "Verified PhoneLink $version for arm64 and x86_64"
