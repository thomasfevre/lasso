#!/usr/bin/env bash

lasso_attach_dmg() {
    local image="$1"
    local mount_point="$2"
    local access_mode="${3:-readonly}"
    local attach_output
    local device

    case "$access_mode" in
        readonly|readwrite) ;;
        *)
            echo "error: unsupported DMG access mode: $access_mode" >&2
            return 1
            ;;
    esac

    attach_output="$(hdiutil attach \
        "-$access_mode" \
        -noverify \
        -noautoopen \
        -mountpoint "$mount_point" \
        "$image")"
    device="$(printf '%s\n' "$attach_output" | awk '/^\/dev\// { print $1; exit }')"
    if [ -z "$device" ]; then
        echo "error: unable to determine mounted DMG device" >&2
        return 1
    fi
    printf '%s\n' "$device"
}

lasso_detach_dmg() {
    local device="$1"
    local mode="${2:-normal}"
    if [ "$mode" = force ]; then
        hdiutil detach "$device" -force >/dev/null
        return
    fi
    # A freshly written volume can still be held by Spotlight or Finder, so a
    # single detach fails with "Resource busy" and aborts the build under set -e.
    # Retry a few times, then fall back to a forced detach.
    local attempt
    for attempt in 1 2 3 4 5; do
        if hdiutil detach "$device" >/dev/null 2>&1; then
            return
        fi
        sleep 2
    done
    hdiutil detach "$device" -force >/dev/null
}
