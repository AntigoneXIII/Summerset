#!/bin/bash
# Builds Lowlight.app into ./build. Pass --install to copy it to ~/Applications and launch it.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP="build/Lowlight.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Lowlight "$APP/Contents/MacOS/Lowlight"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP" >/dev/null
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
    mkdir -p "$HOME/Applications"
    pkill -x Lowlight 2>/dev/null || true
    rm -rf "$HOME/Applications/Lowlight.app"
    cp -R "$APP" "$HOME/Applications/"
    open "$HOME/Applications/Lowlight.app"
    echo "Installed to ~/Applications and launched"
fi
