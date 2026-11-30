#!/bin/bash
# Genera build/TouchbarAddon.app firmada ad-hoc.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh app
APP=build/TouchbarAddon.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp build/TouchbarAddon "$APP/Contents/MacOS/TouchbarAddon"
codesign --force --sign - "$APP"
echo "creada $APP"
