#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG="${CONFIG:-release}"
DIST="$ROOT/dist"
APP="$DIST/OpenPortal.app"
CONTENTS="$APP/Contents"
MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"

echo "Building OpenPortal ($CONFIG)…"
swift build -c "$CONFIG" -Xswiftc -warnings-as-errors

BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"
rm -rf "$APP"
mkdir -p "$MACOS" "$RESOURCES"

cp "$BIN_DIR/OpenPortal" "$MACOS/OpenPortal"
cp "$BIN_DIR/OpenPortalCLI" "$MACOS/OpenPortalCLI"
cp "$ROOT/Resources/Info.plist" "$CONTENTS/Info.plist"
cp "$ROOT/Resources/OpenPortal.entitlements" "$CONTENTS/OpenPortal.entitlements"

swift "$ROOT/scripts/make-icon.swift" "$RESOURCES/AppIcon.icns"

codesign --force --deep --sign - --entitlements "$ROOT/Resources/OpenPortal.entitlements" "$APP"

SIZE_KB="$(du -sk "$APP" | awk '{print $1}')"
SIZE_MB="$(python3 - <<PY
print(f"{int('$SIZE_KB') / 1024:.2f}")
PY
)"
echo "OpenPortal.app size: ${SIZE_MB} MB (${SIZE_KB} KB)"

if [[ "${MAKE_DMG:-0}" == "1" ]]; then
  DMG="$DIST/OpenPortal.dmg"
  rm -f "$DMG"
  STAGE="$DIST/dmg-stage"
  rm -rf "$STAGE"
  mkdir -p "$STAGE"
  cp -R "$APP" "$STAGE/"
  ln -s /Applications "$STAGE/Applications"
  hdiutil create -volname "OpenPortal" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
  rm -rf "$STAGE"
  echo "Wrote $DMG"
fi
