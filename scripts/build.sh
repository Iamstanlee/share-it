#!/usr/bin/env bash
# Builds ShareIt.app into ./build. Pass --universal for an arm64 + x86_64 binary, --install to copy into /Applications.
set -euo pipefail
cd "$(dirname "$0")/.."

ARCH_FLAGS=()
INSTALL=0
for arg in "$@"; do
  case "$arg" in
    --universal) ARCH_FLAGS=(--arch arm64 --arch x86_64) ;;
    --install) INSTALL=1 ;;
  esac
done

echo "▸ Compiling (release)…"
swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN_DIR="$(swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)"

APP="build/ShareIt.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/ShareIt" "$APP/Contents/MacOS/ShareIt"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/Rubik.woff2 Resources/Rubik.ttf Resources/Rubik-OFL.txt "$APP/Contents/Resources/"

echo "▸ Rendering icon…"
TMP="$(mktemp -d)"
ICONSET="$TMP/AppIcon.iconset"
swiftc -O Sources/ShareIt/Support/AppIcon.swift scripts/make_icon.swift -o "$TMP/make_icon"
"$TMP/make_icon" "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

echo "▸ Signing (ad-hoc)…"
codesign --force --deep --sign - "$APP" >/dev/null

if [[ $INSTALL -eq 1 ]]; then
  pkill -x ShareIt 2>/dev/null || true
  rm -rf /Applications/ShareIt.app
  cp -R "$APP" /Applications/
  echo "✓ Installed to /Applications/ShareIt.app"
else
  echo "✓ Built $APP"
fi
