#!/bin/bash
#
# Builds the local developer test app XHotEdge and opens it for hands-on
# testing.
#
# XHotEdge is a separate app bundle with its own bundle id
# (io.github.aakku106.xhotedge). This script:
#   1. builds XHotEdge.app in the repository root,
#   2. stops running XHotEdge, HotEdge, SwipePad and SlideSense processes,
#   3. copies the latest available settings (HotEdge first, then SwipePad,
#      then SlideSense) into XHotEdge's preferences only — never the reverse;
#      production HotEdge never reads XHotEdge's settings,
#   4. opens XHotEdge and brings its Settings window to the front.
#
# XHotEdge always keeps its menu bar icon visible and never opens at login,
# even when copied settings say otherwise. Local development and testing only:
# XHotEdge is not for daily use and may contain breaking changes or serious
# bugs. Your installed HotEdge.app is not modified, but it is quit while you
# test XHotEdge.
#
#   ./scripts/dev-app.sh            # release build
#   ./scripts/dev-app.sh --debug    # debug build
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

DEV_APP_NAME="XHotEdge"
DEV_APP="$ROOT/$DEV_APP_NAME.app"
DEV_BUNDLE_ID="io.github.aakku106.xhotedge"

SETTINGS_KEY="io.github.aakku106.hotedge.settings.v1"
SETTINGS_KEY_PATH='io\.github\.aakku106\.hotedge\.settings\.v1'
LEGACY_KEY_PATH='io\.github\.slidesense\.settings\.v1'

usage() {
    cat <<'USAGE'
Usage: ./scripts/dev-app.sh [--debug]

Builds XHotEdge.app (local developer test build only), stops running
XHotEdge/HotEdge/SwipePad/SlideSense, copies the latest available settings into
XHotEdge, and opens its Settings window.

Options:
  --debug     build in debug configuration (faster rebuilds)
  -h, --help  show this help message
USAGE
}

BUILD_ARGS=(--dev)
for arg in "$@"; do
    case "$arg" in
        --debug) BUILD_ARGS+=(--debug) ;;
        -h|--help) usage; exit 0 ;;
        *)
            echo "error: unknown option: $arg" >&2
            usage >&2
            exit 2
            ;;
    esac
done

echo "==> XHotEdge developer build"
echo "    Local development/testing only — not for daily use."
echo "    It may contain breaking changes or serious bugs; installed HotEdge.app is left intact."
echo "    Bundle id: $DEV_BUNDLE_ID (separate from HotEdge)"

"$ROOT/scripts/build-app.sh" "${BUILD_ARGS[@]}"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/xhotedge-settings.XXXXXX")"
cleanup() {
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

is_running() {
    pgrep -x "$1" >/dev/null 2>&1
}

# Stops every running copy of the named app, first politely and then forcibly.
stop_app() {
    local name="$1"
    if ! is_running "$name"; then
        return 0
    fi
    echo "==> Stopping running $name"
    pkill -x "$name" 2>/dev/null || true
    local attempt
    for ((attempt = 0; attempt < 30; attempt++)); do
        if ! is_running "$name"; then
            return 0
        fi
        sleep 0.1
    done
    echo "    $name did not quit; forcing it to stop"
    pkill -9 -x "$name" 2>/dev/null || true
    sleep 0.2
    if is_running "$name"; then
        echo "error: could not stop $name" >&2
        return 1
    fi
}

# Copies SettingsStore's JSON data from one source preferences domain into
# XHotEdge's preferences only, never production HotEdge's. Mirrors
# SettingsStore's priority and skips missing or malformed data so the next
# source can be tried.
copy_settings() {
    local source_domain="$1"
    local key_path="$2"
    local label="$3"
    local plist="$TMP_DIR/source.plist"
    local raw="$TMP_DIR/settings.b64"
    local data_file="$TMP_DIR/settings.json"

    rm -f "$plist" "$raw" "$data_file"
    if ! /usr/bin/defaults export "$source_domain" - > "$plist" 2>/dev/null; then
        return 1
    fi
    if ! /usr/bin/plutil -extract "$key_path" raw -o - "$plist" > "$raw" 2>/dev/null; then
        return 1
    fi
    if [[ ! -s "$raw" ]]; then
        return 1
    fi
    if ! /usr/bin/base64 -D < "$raw" > "$data_file" 2>/dev/null || [[ ! -s "$data_file" ]]; then
        return 1
    fi
    if ! /usr/bin/osascript -l JavaScript -e 'function run(argv) { JSON.parse(argv[0]); }' "$(cat "$data_file")" >/dev/null 2>&1; then
        echo "warning: ignoring malformed settings from $label" >&2
        return 1
    fi

    local hex
    hex="$(/usr/bin/xxd -p -c 1000000 "$data_file" | /usr/bin/tr -d '\n')"
    if [[ -z "$hex" ]]; then
        return 1
    fi
    /usr/bin/defaults write "$DEV_BUNDLE_ID" "$SETTINGS_KEY" -data "$hex"
    echo "==> Copied settings from $label"
    return 0
}

# Stop old copies before reading their settings so the latest values are flushed.
for app_name in "$DEV_APP_NAME" HotEdge SwipePad SlideSense; do
    stop_app "$app_name"
done

if copy_settings "io.github.aakku106.hotedge" "$SETTINGS_KEY_PATH" "HotEdge"; then
    :
elif copy_settings "io.github.m-alixon.swipepad" "$LEGACY_KEY_PATH" "SwipePad"; then
    :
elif copy_settings "io.github.slidesense" "$LEGACY_KEY_PATH" "SlideSense"; then
    :
else
    echo "==> No valid HotEdge, SwipePad or SlideSense settings found; keeping existing XHotEdge settings"
fi

echo "==> Opening $DEV_APP"
open -n "$DEV_APP"
for ((attempt = 0; attempt < 50; attempt++)); do
    if is_running "$DEV_APP_NAME"; then
        break
    fi
    sleep 0.1
done
if ! is_running "$DEV_APP_NAME"; then
    echo "error: $DEV_APP_NAME did not start; try opening it from $DEV_APP" >&2
    exit 1
fi
sleep 0.8
# A second open triggers applicationShouldHandleReopen, which shows Settings
# even when the copied settings hide the menu bar icon.
open "$DEV_APP"

echo "==> XHotEdge is running"
echo "    The menu bar icon always stays visible and XHotEdge never opens at login."
echo "    Settings opens in front. XHotEdge has its own bundle id, so grant"
echo "    Accessibility to XHotEdge separately if you test media keys."
