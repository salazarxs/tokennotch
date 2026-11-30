#!/bin/bash
# Prueba scripts/install.sh con una carpeta personal falsa: no toca tu sistema ni compila.
set -uo pipefail
cd "$(dirname "$0")/.."
WORK="$(mktemp -d "${TMPDIR:-/tmp}/tbaddon-install.XXXXXX")"
trap 'rm -rf "${WORK:?}"' EXIT
failures=0
fail() { echo "FAIL  $1"; failures=$((failures + 1)); }

mkdir -p "$WORK/project/scripts" "$WORK/bin" "$WORK/sin-swift" "$WORK/mac-viejo"
cp scripts/install.sh scripts/claude-settings.py "$WORK/project/scripts/"
cat > "$WORK/project/scripts/bundle.sh" <<'STUB'
#!/bin/bash
cd "$(dirname "$0")/.." && mkdir -p build/TouchbarAddon.app/Contents/MacOS &&
    echo '#!/bin/sh' > build/TouchbarAddon.app/Contents/MacOS/TouchbarAddon &&
    chmod +x build/TouchbarAddon.app/Contents/MacOS/TouchbarAddon
STUB
# launchctl y pkill falsos: anotan lo que se les pide. Solo `bootstrap` tiene éxito.
printf '#!/bin/bash\necho "launchctl $*" >> "$LOG"\n[ "$1" = bootstrap ]\n' > "$WORK/bin/launchctl"
printf '#!/bin/bash\necho "pkill $*" >> "$LOG"\n' > "$WORK/bin/pkill"
printf '#!/bin/bash\nexit 1\n' > "$WORK/sin-swift/xcrun"
printf '#!/bin/bash\necho 12.7.1\n' > "$WORK/mac-viejo/sw_vers"
chmod +x "$WORK"/project/scripts/bundle.sh "$WORK"/bin/* "$WORK"/sin-swift/* "$WORK"/mac-viejo/*

H="$WORK/home"; APP="$H/Applications/TouchbarAddon.app"; AGENT="$H/Library/LaunchAgents/local.touchbar-addon.plist"
S="$H/.claude/settings.json"; PREVIOUS="$H/.touchbar-addon/statusline-previa.json"
# run <argumentos...>: sin terminal, como cuando no se puede preguntar
run() {
    env -u CLAUDE_CONFIG_DIR HOME="$H" PATH="${EXTRA:+$EXTRA:}$WORK/bin:$PATH" LOG="$WORK/log" \
        "$WORK/project/scripts/install.sh" "$@" </dev/null >"$WORK/out" 2>&1
}
value() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2], {"d": d}))' "$@" 2>/dev/null; }
reset_home() { mv "$H" "$WORK/old.$RANDOM$RANDOM" 2>/dev/null; mkdir -p "$H"; : > "$WORK/log"; }

reset_home
run || fail "instalar sin opciones: código $? $(cat "$WORK/out")"
[ -x "$APP/Contents/MacOS/TouchbarAddon" ] || fail "no copió la app"
[ "$(plutil -extract KeepAlive.SuccessfulExit raw -o - "$AGENT" 2>/dev/null)" = "false" ] || fail "KeepAlive: 'Salir' no funcionaría"
[ "$(plutil -extract RunAtLoad raw -o - "$AGENT" 2>/dev/null)" = "true" ] || fail "no arranca al iniciar sesión"
grep -q '^launchctl bootstrap ' "$WORK/log" || fail "no arrancó el agente"
[ ! -e "$S" ] || fail "sin permiso no debe tocar la configuración"
grep -q -- '--hooks' "$WORK/out" || fail "no explica cómo agregar los hooks"
grep -q -- '--statusline' "$WORK/out" || fail "no explica cómo agregar la línea de estado"
pattern="$(sed -n 's/^pkill -f //p' "$WORK/log" | head -1)"
echo "$APP/Contents/MacOS/TouchbarAddon" | grep -Eq "$pattern" || fail "pkill no encontraría la app abierta"
for sub in hook statusline; do
    echo "$APP/Contents/MacOS/TouchbarAddon $sub" | grep -Eq "$pattern" && fail "pkill mataría '$sub'"
done

run --si || fail "--si: código"
[ "$(value "$S" 'len(d["hooks"])')" = "10" ] || fail "--si: hooks"
[ "$(value "$S" '"statusline" in d["statusLine"]["command"]')" = "True" ] || fail "--si: línea de estado"
run --uninstall || fail "desinstalar: código"
[ "$(value "$S" 'd')" = "{}" ] || fail "desinstalar: dejó algo en la configuración: $(cat "$S")"
[ ! -e "$APP" ] && [ ! -e "$AGENT" ] || fail "desinstalar: quedó la app o el agente"

reset_home; mkdir -p "$H/.claude"
echo '{"model":"x","statusLine":{"type":"command","command":"mi-linea","padding":1},"hooks":{"Stop":[{"hooks":[{"type":"command","command":"mi-sonido"}]}]}}' > "$S"
cp "$S" "$WORK/original"
run --hooks --statusline --no-envolver || fail "--no-envolver: código"
[ "$(value "$S" 'd["statusLine"]["command"]')" = "mi-linea" ] || fail "--no-envolver: tocó la línea ajena"
grep -q -- '--envolver' "$WORK/out" || fail "no explica cómo envolver"
run --si || fail "envolver: código"
[ "$(value "$S" '"TouchbarAddon" in d["statusLine"]["command"]')" = "True" ] || fail "envolver: no puso la propia"
[ "$(value "$PREVIOUS" 'd["command"]')" = "mi-linea" ] || fail "envolver: no guardó la anterior"
run --uninstall || fail "desinstalar envuelta: código"
[ "$(value "$S" 'd')" = "$(value "$WORK/original" 'd')" ] || fail "desinstalar envuelta: no quedó como antes"
[ ! -e "$PREVIOUS" ] || fail "desinstalar envuelta: quedó la previa"

reset_home
env CLAUDE_CONFIG_DIR="$WORK/conf" HOME="$H" PATH="$WORK/bin:$PATH" LOG="$WORK/log" \
    "$WORK/project/scripts/install.sh" --si </dev/null >"$WORK/out" 2>&1 || fail "CLAUDE_CONFIG_DIR: código"
[ -e "$WORK/conf/settings.json" ] && [ ! -e "$S" ] || fail "CLAUDE_CONFIG_DIR: escribió en otro sitio"

reset_home
run --inventada; [ $? -eq 2 ] || fail "opción desconocida: debe salir con 2"
[ ! -e "$APP" ] || fail "opción desconocida: instaló igual"
EXTRA="$WORK/sin-swift" run --si && fail "sin herramientas de Apple: debe fallar"
grep -q 'xcode-select --install' "$WORK/out" || fail "sin herramientas: no dice cómo instalarlas"
EXTRA="$WORK/mac-viejo" run --si && fail "macOS 12: debe fallar"
grep -q 'macOS 13' "$WORK/out" || fail "macOS 12: no explica el requisito"
[ ! -e "$APP" ] && [ ! -e "$S" ] || fail "con requisitos incumplidos no debe instalar nada"

[ $failures -eq 0 ] && echo "install-test OK" || echo "install-test: $failures fallos"
exit $((failures > 0))
