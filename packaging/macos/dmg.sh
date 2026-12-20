#!/usr/bin/env bash
# Packs a built Schulpult.app bundle into a drag-to-install DMG.
#   packaging/macos/dmg.sh <version> <output dir> [app bundle path]
set -euo pipefail
VERSION="$1"; OUT="$2"
APP="${3:-apps/desktop/src-tauri/target/release/bundle/macos/Schulpult.app}"
test -d "$APP" || { echo "App bundle not found: $APP" >&2; exit 1; }
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/Schulpult.app"
ln -s /Applications "$STAGE/Applications"
# Not notarized (no paid Apple account): ad-hoc signature so the app runs on
# Apple Silicon; users confirm the first start (docs/INSTALL.md#macos).
codesign --force --deep --sign - "$STAGE/Schulpult.app"
codesign --verify --deep --strict "$STAGE/Schulpult.app"
mkdir -p "$OUT"
hdiutil create -volname "Schulpult $VERSION" -srcfolder "$STAGE" -ov -format UDZO \
  "$OUT/Schulpult-$VERSION-macos.dmg"
rm -rf "$STAGE"
