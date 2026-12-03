#!/usr/bin/env bash
set -euo pipefail

# Build SwitchMate.app (Release), package SwitchMate-<version>.dmg,
# and optionally sign + update appcast.xml with Sparkle Ed25519 key.
#
# Usage: scripts/build-release.sh [version] [build-number] [release-notes-file]
#
# The release notes are embedded in appcast.xml as a small HTML page that follows the
# system font and light/dark appearance (see scripts/release-notes-html.sh), so Sparkle's
# update dialog shows them natively instead of loading the GitHub release page. Pass a
# Markdown or HTML file as the third argument or in RELEASE_NOTES_FILE; without one, the
# notes list the commits since the previous tag.

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

VERSION="${1:-$(awk -F' = ' '/MARKETING_VERSION/{gsub(/;/,"",$2); print $2; exit}' SwitchMate.xcodeproj/project.pbxproj)}"
BUILD_NUM="${2:-$(awk -F' = ' '/CURRENT_PROJECT_VERSION/{gsub(/;/,"",$2); print $2; exit}' SwitchMate.xcodeproj/project.pbxproj)}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
DERIVED_DATA="${DERIVED_DATA:-$ROOT_DIR/.build-release}"
DIST_DIR="$ROOT_DIR/dist"
DMG_NAME="SwitchMate-${VERSION}.dmg"
DMG_PATH="$DIST_DIR/$DMG_NAME"
SPARKLE_KEY_FILE="${SPARKLE_KEY_FILE:-$HOME/.config/switchmate/sparkle_ed25519.key}"
REPO_SLUG="${REPO_SLUG:-gabrielrs0uza/switchmate}"
RELEASE_NOTES_FILE="${3:-${RELEASE_NOTES_FILE:-}}"
if [ -n "$RELEASE_NOTES_FILE" ] && [ ! -f "$RELEASE_NOTES_FILE" ]; then
  echo "ERROR: release notes file not found: $RELEASE_NOTES_FILE" >&2
  exit 1
fi

if [ -z "${DEVELOPER_DIR:-}" ] && [ -d "/Applications/Xcode.app/Contents/Developer" ]; then
  export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi

echo "==> Building SwitchMate ${VERSION} (${BUILD_NUM}) [Release]..."
rm -rf "$DERIVED_DATA" "$DIST_DIR"
mkdir -p "$DIST_DIR"

xcodebuild \
  -project "$ROOT_DIR/SwitchMate.xcodeproj" \
  -scheme SwitchMate \
  -configuration Release \
  -destination 'platform=macOS' \
  -derivedDataPath "$DERIVED_DATA" \
  MARKETING_VERSION="$VERSION" \
  CURRENT_PROJECT_VERSION="$BUILD_NUM" \
  CODE_SIGN_IDENTITY="-" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=YES \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
  build

APP_PATH="$DERIVED_DATA/Build/Products/Release/SwitchMate.app"
if [ ! -d "$APP_PATH" ]; then
  echo "ERROR: SwitchMate.app not found at $APP_PATH" >&2
  exit 1
fi

echo "==> Signing Sparkle.framework and SwitchMate.app with matching identity ($SIGN_IDENTITY), preserving entitlements..."
# Always align Sparkle.framework's Team ID with SwitchMate.app (avoids dyld Team ID mismatch on launch).
# Keep ad-hoc ("-") free of hardened runtime (--options runtime), which would enforce library validation
# and prevent dyld from loading Sparkle.framework.
RUNTIME_ARGS=()
if [ "$SIGN_IDENTITY" != "-" ]; then
  RUNTIME_ARGS=(--options runtime)
fi
SPARKLE="$APP_PATH/Contents/Frameworks/Sparkle.framework"
if [ -d "$SPARKLE" ]; then
  while IFS= read -r -d '' nested; do
    codesign --force ${RUNTIME_ARGS[@]+"${RUNTIME_ARGS[@]}"} --preserve-metadata=entitlements --sign "$SIGN_IDENTITY" "$nested"
  done < <(find "$SPARKLE/Versions" -depth -type d \( -name "*.xpc" -o -name "*.app" \) -print0)
  while IFS= read -r -d '' tool; do
    codesign --force ${RUNTIME_ARGS[@]+"${RUNTIME_ARGS[@]}"} --sign "$SIGN_IDENTITY" "$tool"
  done < <(find "$SPARKLE/Versions" -type f -name Autoupdate -print0)
  codesign --force ${RUNTIME_ARGS[@]+"${RUNTIME_ARGS[@]}"} --sign "$SIGN_IDENTITY" "$SPARKLE"
fi
codesign --force ${RUNTIME_ARGS[@]+"${RUNTIME_ARGS[@]}"} --preserve-metadata=entitlements --sign "$SIGN_IDENTITY" "$APP_PATH"
codesign --verify --deep --strict --verbose=2 "$APP_PATH"

if codesign -d --entitlements - --xml "$APP_PATH" 2>/dev/null | grep -q "get-task-allow"; then
  echo "ERROR: Release build unexpectedly contains debug get-task-allow entitlement!" >&2
  exit 1
fi

cp -R "$APP_PATH" "$DIST_DIR/SwitchMate.app"

echo "==> Packaging $DMG_NAME..."
STAGING="$DIST_DIR/dmg-staging"
mkdir -p "$STAGING"
cp -R "$DIST_DIR/SwitchMate.app" "$STAGING/SwitchMate.app"
ln -s /Applications "$STAGING/Applications"

hdiutil create \
  -volname "SwitchMate" \
  -srcfolder "$STAGING" \
  -ov \
  -format UDZO \
  -imagekey zlib-level=9 \
  "$DMG_PATH"

rm -rf "$STAGING"

NOTES_HTML_PATH="$DIST_DIR/release-notes-${VERSION}.html"
"$ROOT_DIR/scripts/release-notes-html.sh" "$VERSION" ${RELEASE_NOTES_FILE:+"$RELEASE_NOTES_FILE"} > "$NOTES_HTML_PATH"
echo "==> Release notes: $NOTES_HTML_PATH"

SHA256="$(shasum -a 256 "$DMG_PATH" | awk '{print $1}')"
SIZE_BYTES="$(stat -f%z "$DMG_PATH")"
echo "==> DMG ready: $DMG_PATH ($SIZE_BYTES bytes, sha256=$SHA256)"

if [ -n "${SPARKLE_ED25519_PRIVATE_KEY:-}" ] || [ -f "$SPARKLE_KEY_FILE" ]; then
  if [ -n "${SPARKLE_ED25519_PRIVATE_KEY:-}" ]; then
    echo "==> Signing DMG with Sparkle Ed25519 key (from SPARKLE_ED25519_PRIVATE_KEY env)..."
  else
    echo "==> Signing DMG with Sparkle Ed25519 key ($SPARKLE_KEY_FILE)..."
  fi
  ED_SIG="$(SPARKLE_ED25519_PRIVATE_KEY="${SPARKLE_ED25519_PRIVATE_KEY:-}" swift - "$SPARKLE_KEY_FILE" "$DMG_PATH" <<'SWIFT'
import CryptoKit
import Foundation

let keyPath = CommandLine.arguments[1]
let filePath = CommandLine.arguments[2]
let envKey = ProcessInfo.processInfo.environment["SPARKLE_ED25519_PRIVATE_KEY"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
let keyB64: String
if !envKey.isEmpty {
    keyB64 = envKey
} else {
    keyB64 = try String(contentsOfFile: keyPath, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
}
guard let rawKey = Data(base64Encoded: keyB64) else {
    fputs("Invalid base64 Ed25519 private key\n", stderr)
    exit(1)
}
let priv = try Curve25519.Signing.PrivateKey(rawRepresentation: rawKey)
let fileData = try Data(contentsOf: URL(fileURLWithPath: filePath))
let sig = try priv.signature(for: fileData)
print(sig.base64EncodedString())
SWIFT
)"
  PUB_DATE="$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')"
  DOWNLOAD_URL="https://github.com/${REPO_SLUG}/releases/download/v${VERSION}/${DMG_NAME}"
  RELEASE_NOTES_URL="https://github.com/${REPO_SLUG}/releases/tag/v${VERSION}"
  # "]]>" would end the CDATA section early, so it is split across two sections.
  NOTES_HTML="$(cat "$NOTES_HTML_PATH")"
  NOTES_HTML="${NOTES_HTML//]]>/]]]]><![CDATA[>}"

  cat > "$ROOT_DIR/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle" version="2.0">
    <channel>
        <title>SwitchMate</title>
        <link>https://github.com/${REPO_SLUG}</link>
        <description>SwitchMate automatic updates feed</description>
        <language>en</language>
        <item>
            <title>Version ${VERSION}</title>
            <pubDate>${PUB_DATE}</pubDate>
            <sparkle:version>${BUILD_NUM}</sparkle:version>
            <sparkle:shortVersionString>${VERSION}</sparkle:shortVersionString>
            <sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>
            <description><![CDATA[
${NOTES_HTML}
]]></description>
            <sparkle:fullReleaseNotesLink>${RELEASE_NOTES_URL}</sparkle:fullReleaseNotesLink>
            <enclosure url="${DOWNLOAD_URL}" length="${SIZE_BYTES}" type="application/octet-stream" sparkle:edSignature="${ED_SIG}" />
        </item>
    </channel>
</rss>
XML
  xmllint --noout "$ROOT_DIR/appcast.xml"
  echo "==> Updated and validated appcast.xml with EdDSA signature!"
else
  echo "==> Skipping appcast.xml signing (set SPARKLE_ED25519_PRIVATE_KEY or place key at $SPARKLE_KEY_FILE)"
fi

echo "==> Done!"
