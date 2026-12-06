#!/usr/bin/env bash
# Packs build/macos/Build/Products/Release/Schulpult.app into a drag-to-install DMG.
#   packaging/macos/dmg.sh <version> <output dir>
set -euo pipefail
VERSION="$1"; OUT="$2"
APP="build/macos/Build/Products/Release/Schulpult.app"
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
# Not notarized (no paid Apple account): ad-hoc signature so the app runs on
# Apple Silicon; users confirm the first start (docs/INSTALL.md#macos).
# --deep signs the nested frameworks but drops the app's own entitlements,
# so the app itself is signed again with them (sandbox, network, camera,
# user-selected files, printing).
codesign --force --deep --sign - "$STAGE/Schulpult.app"
codesign --force --sign - --entitlements macos/Runner/Release.entitlements "$STAGE/Schulpult.app"
codesign --verify --deep --strict "$STAGE/Schulpult.app"
for key in app-sandbox network.client device.camera files.user-selected.read-write; do
  codesign -d --entitlements - "$STAGE/Schulpult.app" 2>/dev/null | grep -q "com.apple.security.$key" \
    || { echo "Entitlement com.apple.security.$key missing in the signed app" >&2; exit 1; }
done
mkdir -p "$OUT"
hdiutil create -volname "Schulpult $VERSION" -srcfolder "$STAGE" -ov -format UDZO \
  "$OUT/Schulpult-$VERSION-macos.dmg"
rm -rf "$STAGE"
