#!/usr/bin/env bash
set -euo pipefail

# Install latest SwitchMate release from GitHub directly to /Applications/SwitchMate.app

REPO="${REPO:-gabrielrs0uza/switchmate}"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "==> Fetching latest SwitchMate release from github.com/${REPO}..."
DMG_URL="$(curl -fsSL -H "Accept: application/vnd.github+json" "https://api.github.com/repos/${REPO}/releases/latest" \
  | grep -Eo '"browser_download_url"[[:space:]]*:[[:space:]]*"https://[^"]+\.dmg"' \
  | head -n 1 \
  | sed -E 's/.*"([^"]+)"$/\1/')"

if [ -z "$DMG_URL" ]; then
  echo "ERROR: Could not find a .dmg asset in the latest release of ${REPO}." >&2
  exit 1
fi

DMG_FILE="$TMP_DIR/SwitchMate.dmg"
MOUNT_DIR="$TMP_DIR/mount"
mkdir -p "$MOUNT_DIR"

echo "==> Downloading $DMG_URL..."
curl -fSL "$DMG_URL" -o "$DMG_FILE"

echo "==> Mounting DMG..."
hdiutil attach "$DMG_FILE" -mountpoint "$MOUNT_DIR" -nobrowse -quiet
trap 'hdiutil detach "$MOUNT_DIR" -quiet 2>/dev/null || true; rm -rf "$TMP_DIR"' EXIT

if [ ! -d "$MOUNT_DIR/SwitchMate.app" ]; then
  echo "ERROR: SwitchMate.app not found inside downloaded DMG." >&2
  exit 1
fi

echo "==> Installing to /Applications/SwitchMate.app..."
if pkill -x SwitchMate 2>/dev/null; then
  sleep 1
fi
rm -rf /Applications/SwitchMate.app
cp -R "$MOUNT_DIR/SwitchMate.app" /Applications/SwitchMate.app
xattr -dr com.apple.quarantine /Applications/SwitchMate.app 2>/dev/null || true

hdiutil detach "$MOUNT_DIR" -quiet

# Expose the built-in CLI as `switchmate` (no sudo needed)
BIN_DIR="$HOME/.local/bin"
mkdir -p "$BIN_DIR"
ln -sf "/Applications/SwitchMate.app/Contents/MacOS/SwitchMate" "$BIN_DIR/switchmate"
echo "==> Linked the switchmate CLI at $BIN_DIR/switchmate"
case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *) echo "    Tip: add ~/.local/bin to your PATH to use it: export PATH=\"\$HOME/.local/bin:\$PATH\"" ;;
esac

echo "==> SwitchMate installed! Launching..."
open /Applications/SwitchMate.app
