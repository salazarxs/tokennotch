#!/bin/bash
# Genera build/tokenNotch.app firmada ad-hoc.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh app
APP=build/tokenNotch.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp build/tokenNotch "$APP/Contents/MacOS/tokenNotch"
codesign --force --sign - "$APP"
echo "creada $APP"
