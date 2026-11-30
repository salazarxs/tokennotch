#!/bin/bash
# Compila con swiftc: SwiftPM no funciona solo con las Command Line Tools 14.3
# (falla `xcrun --show-sdk-platform-path`).
#   scripts/build.sh test   compila y ejecuta las pruebas del núcleo
#   scripts/build.sh app    compila el binario en build/tokenNotch
set -euo pipefail
cd "$(dirname "$0")/.."

SWIFTC=(swiftc -target x86_64-apple-macosx13.0 -sdk "$(xcrun --sdk macosx --show-sdk-path)")
[ "$(uname -m)" = arm64 ] && SWIFTC[2]=arm64-apple-macosx13.0
mkdir -p build

"${SWIFTC[@]}" -O -parse-as-library -static -emit-library -emit-module \
    -module-name TokenNotchCore \
    -emit-module-path build/TokenNotchCore.swiftmodule \
    -o build/libTokenNotchCore.a \
    Sources/TokenNotchCore/*.swift

link() { # link <salida> <fuentes...>
    local out="$1"; shift
    "${SWIFTC[@]}" -O -I build -L build -lTokenNotchCore -o "$out" "$@"
}

case "${1:-app}" in
    test) link build/CoreChecks Sources/CoreChecks/*.swift && build/CoreChecks ;;
    app)  link build/tokenNotch Sources/TokenNotch/*.swift ;;
    *)    echo "uso: scripts/build.sh [test|app]" >&2; exit 2 ;;
esac
