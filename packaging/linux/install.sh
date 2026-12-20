#!/usr/bin/env bash
# Installs Schulpult for the current user (no root needed):
#   ~/.local/share/schulpult      the app
#   ~/.local/bin/schulpult        start command
#   menu entry and icon
# Run from the unpacked folder:  ./install.sh      Remove:  ./install.sh --uninstall
set -euo pipefail

APP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/schulpult"
BIN_DIR="$HOME/.local/bin"
DESKTOP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
ICON_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/256x256/apps"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ "${1:-}" == "--uninstall" ]]; then
  rm -rf "$APP_DIR" "$BIN_DIR/schulpult" "$DESKTOP_DIR/dev.nairolf.schulpult.desktop" "$ICON_DIR/dev.nairolf.schulpult.png"
  echo "Schulpult wurde entfernt. (Daten in ~/.local/share/dev.nairolf.schulpult bleiben erhalten.)"
  exit 0
fi

mkdir -p "$APP_DIR" "$BIN_DIR" "$DESKTOP_DIR" "$ICON_DIR"
rm -rf "${APP_DIR:?}"/*
cp "$HERE/schulpult" "$APP_DIR/schulpult"
chmod +x "$APP_DIR/schulpult"
ln -sf "$APP_DIR/schulpult" "$BIN_DIR/schulpult"
cp "$HERE/dev.nairolf.schulpult.png" "$ICON_DIR/dev.nairolf.schulpult.png"
sed "s|^Exec=.*|Exec=$APP_DIR/schulpult|" "$HERE/dev.nairolf.schulpult.desktop" > "$DESKTOP_DIR/dev.nairolf.schulpult.desktop"
if command -v update-desktop-database >/dev/null; then update-desktop-database "$DESKTOP_DIR" || true; fi

echo "Schulpult ist installiert. Start über das App-Menü oder mit: schulpult"
case ":$PATH:" in *":$BIN_DIR:"*) ;; *) echo "Hinweis: $BIN_DIR ist nicht im PATH." ;; esac
