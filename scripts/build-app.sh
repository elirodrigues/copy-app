#!/bin/bash
# Gera dist/CopyShot.app a partir do pacote Swift.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="dist/CopyShot.app"
step() { printf '[%s/4 · %3s%%] %s\n' "$1" "$((($1 - 1) * 25))" "$2"; }

step 1 "Compilando (release)…"
swift build -c release --product CopyShot
BIN="$(swift build -c release --show-bin-path)"

step 2 "Montando o pacote .app…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN/CopyShot" "$APP/Contents/MacOS/CopyShot"
cp Resources/Info.plist "$APP/Contents/Info.plist"
strip -x "$APP/Contents/MacOS/CopyShot"

step 3 "Assinando localmente (ad-hoc)…"
codesign --force --sign - "$APP"

step 4 "Verificando…"
plutil -lint "$APP/Contents/Info.plist" >/dev/null
codesign --verify --strict "$APP"

echo "[100%] Pronto: $PWD/$APP"
