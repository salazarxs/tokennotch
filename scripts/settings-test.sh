#!/bin/bash
# Prueba de scripts/claude-settings.py sobre archivos temporales (no toca ~/.claude).
set -uo pipefail
cd "$(dirname "$0")/.."
WORK="$(mktemp -d "${TMPDIR:-/tmp}/tokennotch-settings.XXXXXX")"
trap 'rm -rf "${WORK:?}"' EXIT
failures=0
fail() { echo "FAIL  $1"; failures=$((failures + 1)); }
run() { python3 -I "$PWD/scripts/claude-settings.py" "$@" 2>&1; }
backups() { find "$WORK" -name "$1.bak-*" | wc -l | tr -d ' '; }
# value <archivo> <expresión de Python sobre `d`>
value() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2], {"d": d}))' "$@"; }
same() { [ "$(value "$1" 'd')" = "$(value "$2" 'd')" ]; }
EVENTS='SessionStart,UserPromptSubmit,PreToolUse,PermissionRequest,PostToolUse,PostToolUseFailure,Notification,Stop,StopFailure,SessionEnd'
count_all() { value "$1" "sorted(sum('tokenNotch.app' in h['command'] for g in v for h in g['hooks']) for v in d['hooks'].values())"; }

# --- hooks ---
H="$WORK/hooks.json"
[ "$(run hooks-state "$H")" = "faltan" ] || fail "sin archivo: estado de hooks"
run hooks-add "$H" >/dev/null || fail "hooks sin archivo: add"
[ "$(value "$H" '",".join(d["hooks"])')" = "$EVENTS" ] || fail "hooks: eventos"
[ "$(value "$H" '",".join(e for e,v in d["hooks"].items() if v[0].get("matcher")=="*")')" = "PreToolUse,PermissionRequest,PostToolUse,PostToolUseFailure" ] || fail "hooks: matcher"
[ "$(value "$H" '{(h["type"], h["timeout"]) for v in d["hooks"].values() for g in v for h in g["hooks"]}')" = "{('command', 5)}" ] || fail "hooks: tipo y tiempo"
command="$(value "$H" 'd["hooks"]["Stop"][0]["hooks"][0]["command"]')"
[ "$command" = 'B="$HOME/Applications/tokenNotch.app/Contents/MacOS/tokenNotch"; [ -x "$B" ] && "$B" hook; exit 0' ] || fail "hooks: comando"
out="$(HOME="$WORK/sin-app" /bin/sh -c "$command" 2>&1)" && [ -z "$out" ] || fail "hook sin app: '$out'"
[ "$(run hooks-state "$H")" = "completos" ] || fail "tras add: estado de hooks"

printf '%s' '{"model":"x","hooks":{"Stop":[{"hooks":[{"type":"command","command":"mi-sonido"}]}],"PreCompact":[{"matcher":"auto","hooks":[{"type":"command","command":"otro"}]}]},"nota":"año"}' > "$H"
cp "$H" "$WORK/hooks.original"
run hooks-add "$H" >/dev/null || fail "hooks ajenos: add"
[ "$(value "$H" '",".join(d)')" = "model,hooks,nota" ] || fail "hooks ajenos: claves"
[ "$(value "$H" '[h["command"][:9] for g in d["hooks"]["Stop"] for h in g["hooks"]]')" = "['mi-sonido', 'B=\"\$HOME/']" ] || fail "hooks ajenos: el propio debe ir después"
[ "$(value "$H" 'd["hooks"]["PreCompact"]')" = "$(value "$WORK/hooks.original" 'd["hooks"]["PreCompact"]')" ] || fail "hooks ajenos: PreCompact cambió"
grep -q 'año' "$H" || fail "hooks: cambió los acentos"
cp "$H" "$WORK/antes"; n="$(backups hooks.json)"
run hooks-add "$H" >/dev/null || fail "repetir hooks-add"
cmp -s "$H" "$WORK/antes" || fail "repetir hooks-add: cambió el archivo"
[ "$(backups hooks.json)" = "$n" ] || fail "repetir hooks-add: respaldo de más"
run hooks-remove "$H" >/dev/null || fail "hooks-remove"
same "$H" "$WORK/hooks.original" || fail "hooks-remove: no volvió al original"

run hooks-add "$H" >/dev/null
python3 -I - "$H" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
del d["hooks"]["SessionEnd"]                                          # falta un evento
d["hooks"]["Notification"][0]["hooks"][0]["command"] = '"$HOME/Applications/tokenNotch.app/Contents/MacOS/tokenNotch" viejo'
d["hooks"]["Stop"][1]["hooks"].append({"type": "command", "command": "compartido"})  # grupo mixto
json.dump(d, open(sys.argv[1], "w"))
PY
[ "$(run hooks-state "$H")" = "faltan" ] || fail "incompletos: estado"
run hooks-add "$H" >/dev/null || fail "incompletos: add"
[ "$(count_all "$H")" = "[0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]" ] || fail "incompletos: uno por evento, obtuve $(count_all "$H")"
[ "$(value "$H" 'd["hooks"]["Notification"][0]["hooks"][0]["command"].endswith("hook; exit 0")')" = "True" ] || fail "incompletos: no actualizó el comando viejo"
run hooks-remove "$H" >/dev/null
[ "$(value "$H" '[h["command"] for g in d["hooks"]["Stop"] for h in g["hooks"]]')" = "['mi-sonido', 'compartido']" ] || fail "grupo mixto: se llevó un hook ajeno"
[ "$(value "$H" '",".join(d["hooks"])')" = "Stop,PreCompact" ] || fail "remove: dejó eventos vacíos"

echo '{}' > "$H"; run hooks-add "$H" >/dev/null; run hooks-remove "$H" >/dev/null
[ "$(value "$H" 'd')" = "{}" ] || fail "remove: dejó la clave hooks vacía"

for bad in '{roto' '{"hooks":[]}' '{"hooks":{"Stop":{}}}'; do
    echo "$bad" > "$H"; cp "$H" "$WORK/malo"
    run hooks-add "$H" >/dev/null && fail "estructura inválida ($bad): add debe fallar"
    cmp -s "$H" "$WORK/malo" || fail "estructura inválida ($bad): la tocó"
done

# --- línea de estado ---
S="$WORK/settings.json"; P="$WORK/home/previa.json"
[ "$(run statusline-state "$S")" = "ninguna" ] || fail "sin archivo: estado"
printf '{\n  "model": "opus",\n  "nota": "año"\n}\n' > "$S"
chmod 600 "$S"; cp "$S" "$WORK/original"
run statusline-add "$S" "$P" >/dev/null || fail "add: código"
[ "$(value "$S" '",".join(d)')" = "model,nota,statusLine" ] || fail "add: claves u orden"
[ "$(stat -f %Lp "$S")" = "600" ] || fail "add: cambió los permisos"
[ "$(backups settings.json)" = "1" ] || fail "add: falta el respaldo"
cmp -s "$(find "$WORK" -name 'settings.json.bak-*' | head -1)" "$WORK/original" || fail "add: respaldo distinto del original"
command="$(value "$S" 'd["statusLine"]["command"]')"
[[ "$command" == *tokenNotch*'"$B" statusline; exit 0' ]] || fail "add: comando"
out="$(HOME="$WORK/sin-app" /bin/sh -c "$command" 2>&1)" && [ -z "$out" ] || fail "comando sin app: '$out'"
cp "$S" "$WORK/antes"
run statusline-add "$S" "$P" >/dev/null || fail "repetir add: código"
cmp -s "$S" "$WORK/antes" || fail "repetir add: cambió el archivo"
run statusline-remove "$S" "$P" >/dev/null || fail "remove: código"
[ "$(value "$S" '",".join(d)')" = "model,nota" ] || fail "remove: no quitó solo statusLine"
[ "$(backups settings.json)" = "2" ] || fail "dos cambios seguidos deben dejar dos respaldos"
find "$WORK" -name 'settings.json.bak-*' -exec cmp -s {} "$WORK/original" \; -print | grep -q . || fail "se pisó el respaldo original"

echo '{"statusLine":{"type":"command","command":"~/mi-linea.sh","padding":2}}' > "$S"; cp "$S" "$WORK/ajena"
[ "$(run statusline-state "$S")" = "ajena" ] || fail "ajena: estado"
run statusline-add "$S" "$P" >/dev/null; [ $? -eq 3 ] || fail "ajena: add debe salir con 3"
run statusline-remove "$S" "$P" >/dev/null || fail "ajena: remove"
cmp -s "$S" "$WORK/ajena" || fail "ajena: la tocó"

run statusline-chain "$S" "$P" >/dev/null || fail "chain: código"
[ "$(run statusline-state "$S")" = "nuestra" ] || fail "chain: estado"
[ "$(value "$S" 'd["statusLine"]["padding"]')" = "2" ] || fail "chain: perdió padding"
same <(printf '{"statusLine":%s}' "$(cat "$P")") "$WORK/ajena" || fail "chain: no guardó la original"
[ "$(stat -f %Lp "$P")" = "600" ] || fail "chain: permisos de la previa"
[ "$(stat -f %Lp "$(dirname "$P")")" = "700" ] || fail "chain: permisos de la carpeta"
cp "$P" "$WORK/previa.antes"
run statusline-chain "$S" "$P" >/dev/null || fail "repetir chain: código"
run statusline-add "$S" "$P" >/dev/null || fail "add tras chain: código"
cmp -s "$P" "$WORK/previa.antes" || fail "repetir: pisó la previa"
run statusline-remove "$S" "$P" >/dev/null || fail "remove tras chain: código"
same "$S" "$WORK/ajena" || fail "remove tras chain: no restauró la original"
[ ! -e "$P" ] || fail "remove tras chain: quedó la previa"

echo '{}' > "$S"; echo '{"command":"vieja"}' > "$P"
run statusline-add "$S" "$P" >/dev/null || fail "add con previa vieja: código"
[ ! -e "$P" ] || fail "add: dejó una previa vieja que se ejecutaría"

echo '{"statusLine":{"type":"otra"}}' > "$S"; cp "$S" "$WORK/rara"
run statusline-chain "$S" "$P" >/dev/null && fail "chain de algo que no es comando debe fallar"
cmp -s "$S" "$WORK/rara" || fail "chain raro: la tocó"

echo '{}' > "$WORK/real.json"; ln -s "$WORK/real.json" "$WORK/enlace.json"
run statusline-add "$WORK/enlace.json" "$P" >/dev/null || fail "enlace: add"
[ -L "$WORK/enlace.json" ] || fail "enlace: dejó de ser un enlace"
[ "$(run statusline-state "$WORK/real.json")" = "nuestra" ] || fail "enlace: no escribió en el destino"

# --- nombre anterior (TouchbarAddon): sus entradas son propias y se reemplazan ---
O="$WORK/anterior.json"; OP="$WORK/home/anterior-previa.json"
echo '{"statusLine":{"type":"command","command":"mi-linea","padding":2},"hooks":{"Stop":[{"hooks":[{"type":"command","command":"mi-sonido"}]}]}}' > "$O"
run hooks-add "$O" >/dev/null; run statusline-chain "$O" "$OP" >/dev/null
sed -i '' 's/tokenNotch/TouchbarAddon/g' "$O"; cp "$O" "$WORK/anterior.copia"; cp "$OP" "$WORK/anterior-previa.copia"
[ "$(run hooks-state "$O")" = "anteriores" ] || fail "anterior: estado de hooks"
[ "$(run statusline-state "$O")" = "nuestra" ] || fail "anterior: estado de la línea"
run hooks-add "$O" >/dev/null || fail "anterior: hooks-add"
run statusline-add "$O" "$OP" >/dev/null || fail "anterior: statusline-add"
grep -q 'TouchbarAddon' "$O" && fail "anterior: quedaron entradas con el nombre viejo"
[ "$(count_all "$O")" = "[1, 1, 1, 1, 1, 1, 1, 1, 1, 1]" ] || fail "anterior: uno por evento, obtuve $(count_all "$O")"
[ "$(run hooks-state "$O")" = "completos" ] || fail "anterior: estado tras actualizar"
[ "$(value "$O" '"tokenNotch" in d["statusLine"]["command"] and d["statusLine"]["padding"] == 2')" = "True" ] || fail "anterior: línea sin actualizar"
cmp -s "$OP" "$WORK/anterior-previa.copia" || fail "anterior: perdió la línea previa"
cp "$WORK/anterior.copia" "$O"
run hooks-remove "$O" >/dev/null || fail "anterior: hooks-remove"
run statusline-remove "$O" "$OP" >/dev/null || fail "anterior: statusline-remove"
grep -q 'TouchbarAddon' "$O" && fail "anterior: remove dejó entradas viejas"
[ "$(value "$O" '[d["statusLine"]["command"], d["hooks"]["Stop"][0]["hooks"][0]["command"]]')" = "['mi-linea', 'mi-sonido']" ] || fail "anterior: remove no dejó lo ajeno"

[ $failures -eq 0 ] && echo "settings-test OK" || echo "settings-test: $failures fallos"
exit $((failures > 0))
