#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/rTracker.app"
STAGING_DIR="$BUILD_DIR/dmg-staging"
DMG_PATH="$BUILD_DIR/rTracker.dmg"

cd "$ROOT_DIR"

# 1. Build release .app bundle with Retina AppIcon.icns
"$ROOT_DIR/scripts/build-app.sh"

# 2. Code sign (uses $SIGNING_IDENTITY if set, otherwise ad-hoc sign)
IDENTITY="${SIGNING_IDENTITY:--}"
echo "Signing $APP_BUNDLE (identity: $IDENTITY)..."
codesign --force --deep --sign "$IDENTITY" "$APP_BUNDLE"

# 3. Create drag-to-Applications DMG staging directory
rm -rf "$STAGING_DIR" "$DMG_PATH"
mkdir -p "$STAGING_DIR"
cp -R "$APP_BUNDLE" "$STAGING_DIR/rTracker.app"
ln -s /Applications "$STAGING_DIR/Applications"

# 4. Pack compressed UDZO disk image
echo "Creating $DMG_PATH..."
hdiutil create \
  -volname "rTracker" \
  -srcfolder "$STAGING_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

rm -rf "$STAGING_DIR"

SIZE="$(du -h "$DMG_PATH" | awk '{print $1}')"
echo "Created $DMG_PATH ($SIZE)"
