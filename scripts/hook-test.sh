#!/bin/bash
# Prueba de integración de `TouchbarAddon hook` y `statusline` con payloads de ejemplo.
set -uo pipefail
cd "$(dirname "$0")/.."
BIN="$PWD/build/TouchbarAddon"
[ -x "$BIN" ] || { echo "falta $BIN: ejecuta scripts/build.sh app" >&2; exit 1; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/tbaddon-hook.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
export TOUCHBAR_ADDON_HOME="$WORK/home"
FILE="$TOUCHBAR_ADDON_HOME/sessions/s1.json"
failures=0

fail() { echo "FAIL  $1"; failures=$((failures + 1)); }

# hook <descripción> <stdin>: exige código 0 y ninguna salida
hook() {
    printf '%s' "$2" | TERM_PROGRAM=Apple_Terminal __CFBundleIdentifier=com.apple.Terminal \
        "$BIN" hook >"$WORK/out" 2>"$WORK/err"
    local code=$?
    [ $code -eq 0 ] || fail "$1: código $code"
    [ ! -s "$WORK/out" ] || fail "$1: escribió en stdout: $(cat "$WORK/out")"
    [ ! -s "$WORK/err" ] || fail "$1: escribió en stderr: $(cat "$WORK/err")"
}

field() { # plutil escribe sus errores en stdout: solo vale su salida si tuvo éxito
    local value
    if value="$(plutil -extract "$1" raw -o - "$FILE" 2>/dev/null)"; then echo "$value"; else echo "<nada>"; fi
}
expect() { local got; got="$(field "$2")"; [ "$got" = "$3" ] || fail "$1: $2 esperaba '$3', obtuve '$got'"; }
payload() { printf '{"session_id":"s1","cwd":"/tmp/mi-proyecto","hook_event_name":"%s"%s}' "$1" "${2:-}"; }

hook "SessionStart" "$(payload SessionStart ',"source":"startup"')"
expect "SessionStart" state idle
expect "SessionStart" project mi-proyecto
expect "SessionStart" terminal Apple_Terminal
expect "SessionStart" bundleId com.apple.Terminal

hook "UserPromptSubmit" "$(payload UserPromptSubmit ',"prompt":"hola"')"
expect "UserPromptSubmit" state working

hook "PreToolUse" "$(payload PreToolUse ',"tool_name":"Bash","tool_input":{"command":"ls"}')"
expect "PreToolUse" state working
expect "PreToolUse" detail Bash
expect "PreToolUse" activity "Bash: ls"
[ "$(field turnStartedAt)" != "<nada>" ] || fail "UserPromptSubmit no marcó el inicio del turno"

hook "PermissionRequest" "$(payload PermissionRequest ',"tool_name":"Bash"')"
expect "PermissionRequest" state waiting

hook "Notification" "$(payload Notification ',"message":"Claude needs your permission","notification_type":"permission_prompt"')"
expect "Notification" state waiting

hook "PostToolUse" "$(payload PostToolUse ',"tool_name":"Bash"')"
expect "PostToolUse" state working

hook "Stop" "$(payload Stop)"
expect "Stop" state done

hook "SessionEnd" "$(payload SessionEnd ',"reason":"other"')"
[ ! -e "$FILE" ] || fail "SessionEnd: el archivo sigue ahí"

# El hook nunca debe molestar a Claude Code, pase lo que pase.
hook "stdin vacío" ""
hook "stdin corrupto" "{no es json"
touch "$WORK/archivo"
TOUCHBAR_ADDON_HOME="$WORK/archivo" hook "carpeta imposible" "$(payload Stop)"

# 40 hooks a la vez sobre la misma sesión: el archivo sigue siendo válido.
hook "previo" "$(payload UserPromptSubmit)"
for i in $(seq 1 40); do
    payload PreToolUse ',"tool_name":"Read"' | "$BIN" hook &
done
wait
expect "concurrencia" state working
expect "concurrencia" detail Read

# --- statusline ---
LIMITS="$TOUCHBAR_ADDON_HOME/limits.json"
USAGE="$TOUCHBAR_ADDON_HOME/usage/s1.json"
LATER=$(($(date +%s) + 3600))

# `alarm` evita que la prueba se cuelgue si el binario abriera la app.
bounded() { perl -e 'alarm 5; exec @ARGV' -- "$@"; }

# status <descripción> <stdin> <stdout esperado>
status() {
    printf '%s' "$2" | bounded "$BIN" statusline >"$WORK/out" 2>"$WORK/err"
    local code=$?
    [ $code -eq 0 ] || fail "$1: código $code"
    [ "$(cat "$WORK/out")" = "$3" ] || fail "$1: stdout esperaba '$3', obtuve '$(cat "$WORK/out")'"
    [ ! -s "$WORK/err" ] || fail "$1: escribió en stderr: $(cat "$WORK/err")"
}
json() { # json <archivo> <ruta> <esperado> <descripción>
    local got
    got="$(plutil -extract "$2" raw -o - "$1" 2>/dev/null)" || got="<nada>"
    [ "$got" = "$3" ] || fail "$4: $2 esperaba '$3', obtuve '$got'"
}
limits() { # limits <% de 5 h>
    printf '"rate_limits":{"five_hour":{"used_percentage":%s,"resets_at":%s},"seven_day":{"used_percentage":12,"resets_at":%s}}' "$1" "$LATER" "$LATER"
}
context='"context_window":{"total_input_tokens":124000,"context_window_size":200000,"used_percentage":62,"current_usage":{"input_tokens":1}}'

status "completa" "{\"session_id\":\"s1\",$context,$(limits 34)}" "ctx 62% · 5h 34% · sem 12%"
json "$USAGE" contextTokens 124000 "completa"
json "$LIMITS" fiveHour.usedPercentage 34 "completa"

cp "$LIMITS" "$WORK/limits.antes"
status "sin límites ni contexto" '{"session_id":"s1","context_window":{"total_input_tokens":0,"used_percentage":null,"current_usage":null},"rate_limits":null}' "5h 34% · sem 12%"
cmp -s "$LIMITS" "$WORK/limits.antes" || fail "un payload sin límites cambió limits.json"
json "$USAGE" contextTokens "<nada>" "sin contexto"

status "stdin vacío" "" ""
status "stdin corrupto" "{no es json" ""
printf '{"session_id":"s1",%s}' "$context" | TOUCHBAR_ADDON_HOME="$WORK/archivo" bounded "$BIN" statusline >/dev/null 2>"$WORK/err" || fail "carpeta imposible: código distinto de 0"
[ ! -s "$WORK/err" ] || fail "carpeta imposible: escribió en stderr"

for i in $(seq 35 74); do
    printf '{"session_id":"s%s",%s}' "$i" "$(limits "$i")" | bounded "$BIN" statusline >/dev/null &
done
wait
json "$LIMITS" fiveHour.usedPercentage 74 "40 a la vez"

average=$(python3 -I - "$BIN" "{\"session_id\":\"s1\",$context,$(limits 74)}" <<'PY'
import subprocess, sys, time
start = time.time()
for _ in range(20):
    subprocess.run([sys.argv[1], "statusline"], input=sys.argv[2].encode(), capture_output=True, timeout=5)
print(int((time.time() - start) * 1000 / 20))
PY
)
echo "statusline: ${average} ms de media"
[ "$average" -lt 50 ] || echo "AVISO  statusline tarda más de 50 ms"

# Con una línea de estado previa se muestra la suya y las cifras se siguen guardando.
PREVIOUS="$TOUCHBAR_ADDON_HOME/statusline-previa.json"
printf '%s' '{"type":"command","command":"printf \"eco: \"; cat"}' > "$PREVIOUS"
rm -f "$USAGE"
sent="{\"session_id\":\"s1\",$context}"
status "línea previa" "$sent" "eco: $sent"
json "$USAGE" contextTokens 124000 "línea previa"
status "línea previa con entrada corrupta" "{no es json" "eco: {no es json"
printf '%s' '{"type":"command","command":"echo ruido >&2; exit 1"}' > "$PREVIOUS"
status "línea previa que falla" "{\"session_id\":\"s1\",$context}" ""
rm -f "$PREVIOUS"

hook "SessionEnd con uso" "$(payload SessionEnd)"
[ ! -e "$USAGE" ] || fail "SessionEnd: el uso sigue ahí"

bounded "$BIN" subcomando-desconocido </dev/null >/dev/null 2>&1 || fail "un subcomando desconocido debe salir sin abrir la app"

[ $failures -eq 0 ] && echo "hook-test OK" || echo "hook-test: $failures fallos"
exit $((failures > 0))
