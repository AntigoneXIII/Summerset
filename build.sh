#!/bin/bash
# Builds Summerset.app into ./build. Pass --install to copy it to ~/Applications and launch it.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP="build/Summerset.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Summerset "$APP/Contents/MacOS/Summerset"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns Resources/MenuBarIcon*.png "$APP/Contents/Resources/"
codesign --force --sign - "$APP" >/dev/null
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
    mkdir -p "$HOME/Applications"
    pkill -x Summerset 2>/dev/null || true
    pkill -x Lowlight 2>/dev/null || true               # earlier name of this app
    rm -rf "$HOME/Applications/Lowlight.app"
    rm -rf "$HOME/Applications/Summerset.app"
    cp -R "$APP" "$HOME/Applications/"
    open "$HOME/Applications/Summerset.app"
    echo "Installed to ~/Applications and launched"
fi
