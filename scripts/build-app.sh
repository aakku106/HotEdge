#!/bin/bash
#
# Builds HotEdge and assembles a proper .app bundle.
#
#   ./scripts/build-app.sh            # release build into ./HotEdge.app
#   ./scripts/build-app.sh --debug    # debug build
#   ./scripts/build-app.sh --dev      # local dev build into ./XHotEdge.app
#   ./scripts/build-app.sh --dev --debug
#
# --dev builds a separate local-only test app with its own bundle id and
# executable name so it can sit next to an installed HotEdge.app. Use
# ./scripts/dev-app.sh (or make dev) to also stop old apps, copy settings and
# open Settings.
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

CONFIG="release"
DEV_BUILD=0
for arg in "$@"; do
    case "$arg" in
        --debug) CONFIG="debug" ;;
        --dev) DEV_BUILD=1 ;;
        *)
            echo "error: unknown option: $arg" >&2
            echo "usage: $0 [--debug] [--dev]" >&2
            exit 2
            ;;
    esac
done

VERSION="$(cat "$ROOT/VERSION" 2>/dev/null || echo "0.1.0")"
APP_NAME="HotEdge"
BUNDLE_ID="io.github.aakku106.hotedge"
if [[ "$DEV_BUILD" == "1" ]]; then
    APP_NAME="XHotEdge"
    BUNDLE_ID="io.github.aakku106.xhotedge"
fi
APP="$ROOT/$APP_NAME.app"

# SwiftPM's Swift Build backend can record the deployment target (13.0) as the
# SDK version in LC_BUILD_VERSION, which makes macOS treat the app as built
# with an old SDK and opt out of the modern system design (Liquid Glass on
# macOS 26+). Pass the real SDK version so the bundle opts in while still
# supporting macOS 13+.
SDK_VERSION="$(xcrun --sdk macosx --show-sdk-version 2>/dev/null || echo "26.0")"
LINKER_FLAGS=(
    -Xlinker -platform_version -Xlinker macos -Xlinker 13.0 -Xlinker "$SDK_VERSION"
)

if [[ "$DEV_BUILD" == "1" ]]; then
    echo "==> Building XHotEdge ($CONFIG, local dev build)"
else
    echo "==> Building ($CONFIG)"
fi
swift build -c "$CONFIG" --product HotEdge "${LINKER_FLAGS[@]}"

BIN_PATH="$(swift build -c "$CONFIG" --show-bin-path)/HotEdge"
if [[ ! -x "$BIN_PATH" ]]; then
    echo "error: built binary not found at $BIN_PATH" >&2
    exit 1
fi

echo "==> Assembling $APP_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_PATH" "$APP/Contents/MacOS/$APP_NAME"

if [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
    cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${VERSION}</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>MIT licensed.</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>HotEdge uses Apple Events to detect YouTube playback in supported browsers and control playing media apps.</string>
</dict>
</plist>
PLIST

# Sign with the local "HotEdge Local Signing" certificate when it exists.
# The same certificate every time means macOS keeps the Accessibility
# permission after a rebuild. XHotEdge uses the same identity but its own
# bundle id, so macOS asks for its Accessibility permission separately.
# If that certificate is missing, fall back to an available Apple Development
# or Developer ID Application identity (also stable across rebuilds). Only use
# ad-hoc signing as a last resort: ad-hoc grants are tied to the binary hash,
# so macOS resets Accessibility after every rebuild.
SIGN_NAME="HotEdge Local Signing"
SIGN_HASH="$(security find-certificate -c "$SIGN_NAME" -Z 2>/dev/null | awk '/SHA-1/ {print $3; exit}' || true)"
SIGN_LABEL="\"$SIGN_NAME\""
if [[ -z "$SIGN_HASH" ]]; then
    SIGN_HASH="$(security find-identity -v -p codesigning 2>/dev/null | awk '/"(Apple Development|Developer ID Application):/ {print $2; exit}' || true)"
    SIGN_LABEL="local Apple Development/Developer ID identity"
fi
if [[ -n "$SIGN_HASH" ]]; then
    echo "==> Signing with $SIGN_LABEL"
    codesign --force --sign "$SIGN_HASH" --timestamp=none "$APP"
else
    echo "==> Signing (ad-hoc, no identity)"
    codesign --force --sign - --timestamp=none "$APP" >/dev/null 2>&1 || {
        echo "warning: ad-hoc codesigning failed; the app may still run" >&2
    }
fi

echo "==> Done: $APP"
if [[ "$DEV_BUILD" == "1" ]]; then
    echo "    XHotEdge is a local developer test build (not for daily use)."
    echo "    Copy settings and open it with: ./scripts/dev-app.sh or make dev"
else
    echo "    Open it with: open \"$APP\""
    echo "    Install with: make install"
fi
