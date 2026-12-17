#!/bin/bash
#
# Builds SwipePad and installs it into /Applications.
#
#   ./scripts/install.sh                              # build + install
#   INSTALL_DIR="$HOME/Applications" ./scripts/install.sh
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="SwipePad"
BUNDLE="$APP_NAME.app"
INSTALL_DIR="${INSTALL_DIR:-/Applications}"

"$ROOT/scripts/build-app.sh"

if [[ ! -d "$INSTALL_DIR" ]]; then
    echo "error: $INSTALL_DIR does not exist" >&2
    exit 1
fi
if [[ ! -w "$INSTALL_DIR" ]]; then
    echo "error: $INSTALL_DIR is not writable; set INSTALL_DIR to a writable folder" >&2
    exit 1
fi

# Replace a running copy cleanly. The old process keeps its own inode, so the
# bundle can be swapped underneath it, but quitting avoids confusing behaviour.
if pgrep -x "$APP_NAME" >/dev/null 2>&1; then
    echo "==> Quitting the running $APP_NAME"
    pkill -x "$APP_NAME" 2>/dev/null || true
    sleep 0.5
fi

DEST="$INSTALL_DIR/$BUNDLE"
rm -rf "$DEST"
cp -R "$ROOT/$BUNDLE" "$INSTALL_DIR/"

codesign --verify --deep --strict "$DEST"
echo "==> Installed $DEST"
echo "    Open it with: open \"$DEST\""
