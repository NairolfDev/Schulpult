#!/usr/bin/env bash
# Packs build/macos/Build/Products/Release/Units.app into a drag-to-install DMG.
#   packaging/macos/dmg.sh <version> <output dir>
set -euo pipefail
VERSION="$1"; OUT="$2"
APP="build/macos/Build/Products/Release/Units.app"
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
# Not notarized (no paid Apple account): ad-hoc signature so the app runs on
# Apple Silicon; users confirm the first start (docs/INSTALL.md#macos).
codesign --force --deep --sign - "$STAGE/Units.app"
mkdir -p "$OUT"
hdiutil create -volname "Units $VERSION" -srcfolder "$STAGE" -ov -format UDZO \
  "$OUT/Units-$VERSION-macos.dmg"
rm -rf "$STAGE"
