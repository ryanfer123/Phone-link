#!/bin/bash
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
cd "$SRCROOT/HomeShare"
out="$TARGET_BUILD_DIR/$CONTENTS_FOLDER_PATH/Helpers"
mkdir -p "$out"
tmp="$DERIVED_FILE_DIR/HomeShare"
mkdir -p "$tmp"
parts=()
for cpu in $ARCHS; do
    case "$cpu" in
        arm64) arch=arm64 ;;
        x86_64) arch=amd64 ;;
        *) exit 1 ;;
    esac
    GOOS=darwin GOARCH=$arch CGO_ENABLED=0 go build -mod=readonly -trimpath -ldflags="-s -w" -o "$tmp/$cpu" .
    parts+=("$tmp/$cpu")
done
lipo -create "${parts[@]}" -output "$out/PhoneLinkHome"
codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" "$out/PhoneLinkHome"
