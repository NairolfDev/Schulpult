#!/usr/bin/env bash
# Installs Units for the current user (no root needed):
#   ~/.local/share/units      the app
#   ~/.local/bin/units        start command
#   menu entry and icon
# Run from the unpacked folder:  ./install.sh      Remove:  ./install.sh --uninstall
set -euo pipefail

APP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/units"
BIN_DIR="$HOME/.local/bin"
DESKTOP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
ICON_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/256x256/apps"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ "${1:-}" == "--uninstall" ]]; then
  rm -rf "$APP_DIR" "$BIN_DIR/units" "$DESKTOP_DIR/dev.nairolf.units.desktop" "$ICON_DIR/dev.nairolf.units.png"
  echo "Units wurde entfernt. (Daten in ~/.local/share/dev.nairolf.units bleiben erhalten.)"
  exit 0
fi

mkdir -p "$APP_DIR" "$BIN_DIR" "$DESKTOP_DIR" "$ICON_DIR"
rm -rf "${APP_DIR:?}"/*
cp -r "$HERE"/units "$HERE"/lib "$HERE"/data "$APP_DIR"/
ln -sf "$APP_DIR/units" "$BIN_DIR/units"
cp "$HERE/dev.nairolf.units.png" "$ICON_DIR/dev.nairolf.units.png"
sed "s|^Exec=.*|Exec=$APP_DIR/units|" "$HERE/dev.nairolf.units.desktop" > "$DESKTOP_DIR/dev.nairolf.units.desktop"
if command -v update-desktop-database >/dev/null; then update-desktop-database "$DESKTOP_DIR" || true; fi

echo "Units ist installiert. Start über das App-Menü oder mit: units"
case ":$PATH:" in *":$BIN_DIR:"*) ;; *) echo "Hinweis: $BIN_DIR ist nicht im PATH." ;; esac
