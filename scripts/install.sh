#!/bin/bash
# Compila e instala la app en ~/Applications y la arranca al iniciar sesión.
#   scripts/install.sh              instala o actualiza; pregunta antes de tocar la configuración
#   scripts/install.sh --si         acepta todo sin preguntar
#   scripts/install.sh --uninstall  quita la app y deja la configuración como estaba
# Para decidir cada cosa sin que pregunte:
#   --hooks / --no-hooks            sesiones y actividad
#   --statusline / --no-statusline  tokens y límites de uso
#   --envolver / --no-envolver      si ya tienes otra línea de estado, conservarla y sumar la de la app
set -euo pipefail
cd "$(dirname "$0")/.."

LABEL=local.tokennotch
APP="$HOME/Applications/tokenNotch.app"
AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"
DATA="$HOME/.tokennotch"
DOMAIN="gui/$(id -u)"
SETTINGS="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"
PREVIOUS="$DATA/statusline-previa.json"
# La app se llamaba TouchbarAddon: se reemplaza al instalar y se quita al desinstalar.
OLD_LABEL=local.touchbar-addon
OLD_APP="$HOME/Applications/TouchbarAddon.app"
OLD_AGENT="$HOME/Library/LaunchAgents/$OLD_LABEL.plist"
OLD_DATA="$HOME/.touchbar-addon"
claude_settings() { python3 -I "$PWD/scripts/claude-settings.py" "$@"; }

ACTION=install
HOOKS=preguntar
STATUSLINE=preguntar
WRAP=preguntar
for option in "$@"; do
    case "$option" in
        --si) HOOKS=si; STATUSLINE=si; WRAP=si ;;
        --hooks) HOOKS=si ;;
        --no-hooks) HOOKS=no ;;
        --statusline) STATUSLINE=si ;;
        --no-statusline) STATUSLINE=no ;;
        --envolver) WRAP=si ;;
        --no-envolver) WRAP=no ;;
        --uninstall) ACTION=uninstall ;;
        *)
            echo "opción desconocida: $option" >&2
            echo "uso: scripts/install.sh [--si|--[no-]hooks|--[no-]statusline|--[no-]envolver|--uninstall]" >&2
            exit 2 ;;
    esac
done

# wants <si|no|preguntar> <pregunta>: sin terminal no se puede preguntar y la respuesta es no.
wants() {
    case "$1" in
        si) return 0 ;;
        no) return 1 ;;
    esac
    [ -t 0 ] || return 1
    local answer
    read -r -p "$2 [s/N] " answer
    [[ "$answer" == [sS]* ]]
}

# stop_app <etiqueta de launchd> <nombre de la app>
stop_app() {
    if launchctl bootout "$DOMAIN/$1" 2>/dev/null; then
        # bootout es asíncrono: esperar a que launchd suelte el servicio.
        for _ in $(seq 1 50); do
            launchctl print "$DOMAIN/$1" >/dev/null 2>&1 || break
            /bin/sleep 0.1
        done
    fi
    # Una copia abierta a mano impediría arrancar la nueva. El `$` deja fuera
    # a `hook` y `statusline`, que pueden estar corriendo para Claude Code.
    pkill -f "$2.app/Contents/MacOS/$2$" || true
}

# Quita la app con el nombre anterior y pasa sus datos (configuración y tu línea
# de estado previa) a la carpeta nueva, sin pisar lo que ya haya en ella.
replace_old_app() {
    if [ -e "$OLD_APP" ] || [ -e "$OLD_AGENT" ]; then
        stop_app "$OLD_LABEL" TouchbarAddon
        rm -rf "$OLD_APP"
        rm -f "$OLD_AGENT"
    fi
    if [ -d "$OLD_DATA" ] && [ ! -e "$DATA" ]; then
        mv "$OLD_DATA" "$DATA"
    fi
}

if [ "$ACTION" = uninstall ]; then
    stop_app "$LABEL" tokenNotch
    replace_old_app
    claude_settings hooks-remove "$SETTINGS" || echo "revisa los hooks en $SETTINGS"
    claude_settings statusline-remove "$SETTINGS" "$PREVIOUS" || echo "revisa la statusLine en $SETTINGS"
    rm -rf "$APP"
    rm -f "$AGENT"
    echo "desinstalada. Los datos de la app siguen en ~/.tokennotch por si quieres borrarlos."
    exit 0
fi

# Requisitos, antes de cambiar nada.
version="$(sw_vers -productVersion)"
if [ "${version%%.*}" -lt 13 ]; then
    echo "necesitas macOS 13 o posterior (este Mac tiene $version)." >&2
    exit 1
fi
if ! xcrun --find swiftc >/dev/null 2>&1; then
    echo "faltan las herramientas de Apple. Ejecuta  xcode-select --install  y vuelve a intentarlo." >&2
    exit 1
fi

scripts/bundle.sh
stop_app "$LABEL" tokenNotch
replace_old_app
mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents" "$DATA"
chmod 700 "$DATA"
rm -rf "$APP"
cp -R build/tokenNotch.app "$APP"

# `KeepAlive` solo ante fallos: así el botón "Salir" deja la app cerrada.
cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$LABEL</string>
    <key>ProgramArguments</key><array><string>$APP/Contents/MacOS/tokenNotch</string></array>
    <key>RunAtLoad</key><true/>
    <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
    <key>LimitLoadToSessionType</key><string>Aqua</string>
    <key>ProcessType</key><string>Interactive</string>
    <key>StandardErrorPath</key><string>$HOME/.tokennotch/app.log</string>
</dict>
</plist>
PLIST
plutil -lint "$AGENT" >/dev/null
launchctl bootstrap "$DOMAIN" "$AGENT"
echo "instalada en $APP"

# Los hooks son la fuente de las sesiones y de lo que hace Claude.
case "$(claude_settings hooks-state "$SETTINGS" || echo error)" in
    completos) claude_settings hooks-add "$SETTINGS" ;;
    # Ya se aceptaron con el nombre anterior: se actualizan sin volver a preguntar.
    anteriores) claude_settings hooks-add "$SETTINGS" || echo "no pude actualizar los hooks." ;;
    faltan)
        if wants "$HOOKS" "¿Agrego los hooks a $SETTINGS (con respaldo)? Sin ellos no se ven las sesiones."; then
            claude_settings hooks-add "$SETTINGS" || echo "no pude agregar los hooks."
        else
            echo "sin hooks la app no muestra sesiones: scripts/install.sh --hooks"
        fi ;;
    *) echo "no pude leer $SETTINGS: los hooks quedan sin configurar." ;;
esac

# La línea de estado es la única fuente de los tokens y los límites de uso.
case "$(claude_settings statusline-state "$SETTINGS" || echo error)" in
    nuestra) claude_settings statusline-add "$SETTINGS" "$PREVIOUS" ;;
    ninguna)
        if wants "$STATUSLINE" "¿Agrego la línea de estado a $SETTINGS (con respaldo)? Sin ella no hay tokens ni límites."; then
            claude_settings statusline-add "$SETTINGS" "$PREVIOUS" || echo "no pude agregar la línea de estado."
        else
            echo "sin línea de estado no hay tokens ni límites: scripts/install.sh --statusline"
        fi ;;
    ajena)
        if wants "$WRAP" "Ya tienes una línea de estado. ¿La envuelvo? Se seguirá viendo igual y la app recibirá tokens y límites."; then
            claude_settings statusline-chain "$SETTINGS" "$PREVIOUS" || echo "no pude envolver tu línea de estado."
        else
            echo "conservo tu línea de estado sin cambios: la app no recibirá tokens ni límites (scripts/install.sh --envolver)"
        fi ;;
    *) echo "no pude leer $SETTINGS: la línea de estado queda sin configurar." ;;
esac

echo "Listo: busca el personaje en la barra de menú. Las sesiones abiertas de Claude Code aparecen con su siguiente actividad."
