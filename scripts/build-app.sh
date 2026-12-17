#!/bin/bash
#
# Builds HotEdge and assembles a proper .app bundle.
#
#   ./scripts/build-app.sh            # release build into ./HotEdge.app
#   ./scripts/build-app.sh --debug    # debug build
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

CONFIG="release"
if [[ "${1:-}" == "--debug" ]]; then
    CONFIG="debug"
fi

VERSION="$(cat "$ROOT/VERSION" 2>/dev/null || echo "0.1.0")"
APP_NAME="HotEdge"
APP="$ROOT/$APP_NAME.app"
BUNDLE_ID="io.github.aakku106.hotedge"

# SwiftPM's Swift Build backend can record the deployment target (13.0) as the
# SDK version in LC_BUILD_VERSION, which makes macOS treat the app as built
# with an old SDK and opt out of the modern system design (Liquid Glass on
# macOS 26+). Pass the real SDK version so the bundle opts in while still
# supporting macOS 13+.
SDK_VERSION="$(xcrun --sdk macosx --show-sdk-version 2>/dev/null || echo "26.0")"
LINKER_FLAGS=(
    -Xlinker -platform_version -Xlinker macos -Xlinker 13.0 -Xlinker "$SDK_VERSION"
)

echo "==> Building ($CONFIG)"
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
</dict>
</plist>
PLIST

# Sign with the local "HotEdge Local Signing" certificate when it exists.
# The same certificate every time means macOS keeps the Accessibility
# permission after a rebuild. Without it, fall back to ad-hoc signing.
SIGN_NAME="HotEdge Local Signing"
SIGN_HASH="$(security find-certificate -c "$SIGN_NAME" -Z 2>/dev/null | awk '/SHA-1/ {print $3; exit}' || true)"
if [[ -n "$SIGN_HASH" ]]; then
    echo "==> Signing with \"$SIGN_NAME\""
    codesign --force --sign "$SIGN_HASH" --timestamp=none "$APP"
else
    echo "==> Signing (ad-hoc, no identity)"
    codesign --force --sign - --timestamp=none "$APP" >/dev/null 2>&1 || {
        echo "warning: ad-hoc codesigning failed; the app may still run" >&2
    }
fi

echo "==> Done: $APP"
echo "    Open it with: open \"$APP\""
echo "    Install with: make install"
