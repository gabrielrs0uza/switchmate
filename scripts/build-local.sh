#!/usr/bin/env bash
set -euo pipefail

# Build SwitchMate from source and install to /Applications/SwitchMate.app

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
DERIVED_DATA="${DERIVED_DATA:-$ROOT_DIR/.build-local}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"

if [ ! -d "$DEVELOPER_DIR" ]; then
  echo "ERROR: Full Xcode is required at $DEVELOPER_DIR (or set DEVELOPER_DIR)." >&2
  exit 1
fi

echo "==> Building SwitchMate (Release) from source..."
xcodebuild \
  -project "$ROOT_DIR/SwitchMate.xcodeproj" \
  -scheme SwitchMate \
  -configuration Release \
  -destination 'platform=macOS' \
  -derivedDataPath "$DERIVED_DATA" \
  CODE_SIGN_IDENTITY="-" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=YES \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
  build

APP_SRC="$DERIVED_DATA/Build/Products/Release/SwitchMate.app"
APP_DST="/Applications/SwitchMate.app"

# Xcode signs ad hoc ("-") so SPM package targets never need the identity. Re-sign inside out
# with $SIGN_IDENTITY: Sparkle's XPC services and Updater.app, its Autoupdate tool, the framework,
# then the app (keeping its Sparkle mach-lookup entitlements). No hardened runtime: with a
# self-signed identity it turns on library validation and dyld rejects Sparkle.framework.
echo "==> Signing Sparkle.framework and SwitchMate.app with identity: $SIGN_IDENTITY"
SPARKLE="$APP_SRC/Contents/Frameworks/Sparkle.framework"
if [ -d "$SPARKLE" ]; then
  while IFS= read -r -d '' nested; do
    codesign --force --preserve-metadata=entitlements --sign "$SIGN_IDENTITY" "$nested"
  done < <(find "$SPARKLE/Versions" -depth -type d \( -name "*.xpc" -o -name "*.app" \) -print0)
  while IFS= read -r -d '' tool; do
    codesign --force --sign "$SIGN_IDENTITY" "$tool"
  done < <(find "$SPARKLE/Versions" -type f -name Autoupdate -print0)
  codesign --force --sign "$SIGN_IDENTITY" "$SPARKLE"
fi
codesign --force --preserve-metadata=entitlements --sign "$SIGN_IDENTITY" "$APP_SRC"
codesign --verify --deep --strict "$APP_SRC"
echo "==> Signature verified"

echo "==> Installing to $APP_DST..."
pkill -x SwitchMate 2>/dev/null || true
sleep 1
rm -rf "$APP_DST"
cp -R "$APP_SRC" "$APP_DST"

# Expose the built-in CLI as `switchmate` (no sudo needed)
BIN_DIR="$HOME/.local/bin"
mkdir -p "$BIN_DIR"
ln -sf "/Applications/SwitchMate.app/Contents/MacOS/SwitchMate" "$BIN_DIR/switchmate"
echo "==> Linked the switchmate CLI at $BIN_DIR/switchmate"
case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *) echo "    Tip: add ~/.local/bin to your PATH to use it: export PATH=\"\$HOME/.local/bin:\$PATH\"" ;;
esac

echo "==> Installed! Launching SwitchMate..."
open "$APP_DST"
