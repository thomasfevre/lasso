#!/usr/bin/env bash
# Creates a polished, dependency-free macOS installer image containing Lasso.app
# and an Applications shortcut. Finder writes the layout into .DS_Store before
# the read-write image is converted to the final compressed DMG.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/dmg/common.sh"
VERSION="$(tr -d '\r\n' < "$ROOT/VERSION")"
APP="${1:-$ROOT/build/Lasso.app}"
OUTPUT="${2:-$ROOT/build/Lasso-${VERSION}-macos.dmg}"
VOLUME_NAME="Lasso ${VERSION}"
WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/lasso-dmg.XXXXXX")"
STAGING="$WORK_DIR/staging"
MOUNT_POINT="$WORK_DIR/mount"
READ_WRITE_DMG="$WORK_DIR/Lasso-rw.dmg"
DEVICE=""

cleanup() {
    if [ -n "$DEVICE" ]; then
        lasso_detach_dmg "$DEVICE" force >/dev/null 2>&1 || true
    fi
    rm -rf "$WORK_DIR"
}
trap cleanup EXIT

if [ ! -d "$APP" ]; then
    echo "error: app bundle not found at $APP" >&2
    exit 1
fi

for command in hdiutil osascript swift; do
    if ! command -v "$command" >/dev/null 2>&1; then
        echo "error: required command is unavailable: $command" >&2
        exit 1
    fi
done

mkdir -p "$STAGING/.background" "$STAGING/.fseventsd" "$MOUNT_POINT" "$(dirname "$OUTPUT")"
touch "$STAGING/.fseventsd/no_log" "$STAGING/.metadata_never_index"
ditto --norsrc --noextattr "$APP" "$STAGING/Lasso.app"
ln -s /Applications "$STAGING/Applications"
swift "$ROOT/scripts/dmg/Background.swift" "$STAGING/.background/background.png"
chflags hidden "$STAGING/.background" "$STAGING/.fseventsd" "$STAGING/.metadata_never_index"

hdiutil create \
    -ov \
    -srcfolder "$STAGING" \
    -volname "$VOLUME_NAME" \
    -fs HFS+ \
    -format UDRW \
    "$READ_WRITE_DMG" >/dev/null

DEVICE="$(lasso_attach_dmg "$READ_WRITE_DMG" "$MOUNT_POINT" readwrite)"

osascript - "$MOUNT_POINT" <<'APPLESCRIPT'
on run arguments
    set mountPath to item 1 of arguments
    set dmgFolder to POSIX file mountPath as alias
    set backgroundFile to POSIX file (mountPath & "/.background/background.png") as alias
    tell application "Finder"
        open dmgFolder
        set dmgWindow to container window of dmgFolder
        tell dmgWindow
            set current view to icon view
            set toolbar visible to false
            set statusbar visible to false
            set pathbar visible to false
            set sidebar width to 0
            set bounds to {120, 120, 780, 540}
        end tell
        set viewOptions to icon view options of dmgWindow
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 96
        set text size of viewOptions to 13
        set background picture of viewOptions to backgroundFile
        set position of item "Lasso.app" of dmgFolder to {175, 220}
        set position of item "Applications" of dmgFolder to {485, 220}
        try
            set position of item ".background" of dmgFolder to {100, 520}
            set position of item ".fseventsd" of dmgFolder to {330, 520}
            set position of item ".metadata_never_index" of dmgFolder to {560, 520}
        end try
        update dmgFolder without registering applications
        delay 2
        close dmgWindow
    end tell
end run
APPLESCRIPT

sync
lasso_detach_dmg "$DEVICE"
DEVICE=""

rm -f "$OUTPUT"
hdiutil convert \
    "$READ_WRITE_DMG" \
    -format UDZO \
    -imagekey zlib-level=9 \
    -ov \
    -o "$OUTPUT" >/dev/null

echo "Installer image: $OUTPUT"
