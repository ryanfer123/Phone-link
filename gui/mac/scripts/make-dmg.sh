#!/bin/bash
# Packages a built PhoneLink.app as a drag-to-install disk image: the app beside a link to /Applications,
# on an APFS volume, LZFSE-compressed (ULFO), named <app name>-<CFBundleShortVersionString>.dmg. Uses
# `diskutil image`, which replaces the deprecated `hdiutil create`.
#
#     make-dmg.sh <path/to/PhoneLink.app> <output dir>
#
# The image itself is not signed; the app keeps its signature, and its notarization ticket when
# notarize.sh exported it. Without one, Gatekeeper on another Mac blocks the first launch until the user
# allows it.
set -euo pipefail

if [ $# -ne 2 ]; then
    echo "usage: $0 <path/to/App.app> <output dir>" >&2
    exit 1
fi
app="$1"
out_dir="$2"
if [ ! -d "$app" ]; then
    echo "error: $app does not exist; build the Release app first" >&2
    exit 1
fi

info="$app/Contents/Info.plist"
name="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleName' "$info")"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$info")"
dmg="$out_dir/$name-$version.dmg"

staging="$(mktemp -d)"
trap 'rm -rf "$staging"' EXIT
ditto "$app" "$staging/$(basename "$app")"
ln -s /Applications "$staging/Applications"
root="$(cd "$(dirname "$0")/../../.." && pwd)"
# The original author's MIT notice has to travel with every copy. It lives in the README.
{
    echo "Phone Link for Mac is built on nnnlog/phone-link by Chansol Park (nlog)."
    echo "https://github.com/nnnlog/phone-link"
    echo
    sed -n '/<!-- credits:start/,/<!-- credits:end/p' "$root/README.md" | sed '/^<!--/d; /^```/d'
} >"$staging/Credits.txt"
if ! grep -q '^Copyright (c) 2026 Chansol Park' "$staging/Credits.txt" ||
    ! grep -q '^SOFTWARE\.$' "$staging/Credits.txt"; then
    echo "error: README.md no longer holds the original author's full license notice" >&2
    exit 1
fi
cp "$root/LICENSE" "$staging/License.txt"
cp "$root/engine/vendor/postcard-1.1.3/LICENSE-MIT" "$staging/License - Postcard.txt"
cp "$root/docs/Start.txt" "$staging/Start Here.txt"

mkdir -p "$out_dir"
rm -f "$dmg"
diskutil image create from --format ULFO --volumeName "$name" "$staging" "$dmg" >/dev/null
hdiutil verify -quiet "$dmg"
echo "$dmg"
