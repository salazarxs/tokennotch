"""Pone o quita en un settings.json de Claude Code lo que tokenNotch necesita.

uso: claude-settings.py <acción> <settings.json> [<línea-previa.json>]

  hooks-state        completos | faltan | anteriores (hay alguno con el nombre viejo)
  hooks-add          agrega los hooks que falten y actualiza los propios
  hooks-remove       quita solo los propios
  statusline-state   ninguna | nuestra | ajena
  statusline-add     pone la statusLine si no hay una ajena (sale con 3 si la hay)
  statusline-chain   envuelve la ajena: guarda la original en <línea-previa.json>
  statusline-remove  quita la propia y restaura la original si la había

Las acciones statusline-add, -chain y -remove necesitan <línea-previa.json>.
Nunca toca un archivo que no sea JSON válido ni entradas ajenas.
Antes de cambiar un archivo existente guarda una copia `<archivo>.bak-<fecha>`.
"""
import copy
import json
import os
import shutil
import sys
import tempfile
import time

APP = "tokenNotch.app/Contents/MacOS/tokenNotch"
# El nombre anterior: sus entradas siguen siendo propias, para reemplazarlas o quitarlas.
OLD_APP = "TouchbarAddon.app/Contents/MacOS/TouchbarAddon"
# Evento -> matcher (solo los de herramientas lo llevan).
EVENTS = {
    "SessionStart": None, "UserPromptSubmit": None, "PreToolUse": "*",
    "PermissionRequest": "*", "PostToolUse": "*", "PostToolUseFailure": "*",
    "Notification": None, "Stop": None, "StopFailure": None, "SessionEnd": None,
}


def command(subcommand):
    # Si la app no está instalada no hace nada ni falla.
    return f'B="$HOME/Applications/{APP}"; [ -x "$B" ] && "$B" {subcommand}; exit 0'


def mentions(entry, app):
    return isinstance(entry, dict) and app in str(entry.get("command"))


def is_ours(entry):
    return mentions(entry, APP) or mentions(entry, OLD_APP)


def load(path):
    if not os.path.exists(path):
        return {}
    with open(path, encoding="utf-8") as handle:
        data = json.load(handle)
    if not isinstance(data, dict):
        raise ValueError("no es un objeto JSON")
    return data


def write(path, data, mode):
    # Se escribe en el destino real para no reemplazar un enlace simbólico.
    target = os.path.realpath(path)
    folder = os.path.dirname(target)
    if not os.path.isdir(folder):
        os.makedirs(folder)
        os.chmod(folder, 0o700)
    if os.path.exists(target):
        mode = os.stat(target).st_mode & 0o777
    descriptor, temporary = tempfile.mkstemp(dir=folder, suffix=".tmp")
    with os.fdopen(descriptor, "w", encoding="utf-8") as handle:
        json.dump(data, handle, indent=2, ensure_ascii=False)
        handle.write("\n")
    os.chmod(temporary, mode)
    os.replace(temporary, target)


def save(path, data):
    if os.path.exists(path):
        base = f"{path}.bak-{time.strftime('%Y%m%d-%H%M%S')}"
        backup, number = base, 1
        # Dos cambios en el mismo segundo no deben pisar la primera copia.
        while os.path.exists(backup):
            backup, number = f"{base}-{number}", number + 1
        shutil.copy2(path, backup)
        print(f"respaldo en {backup}")
    write(path, data, 0o600)


# --- hooks ---

def valid_groups(groups):
    return isinstance(groups, list) and all(
        isinstance(group, dict) and isinstance(group.get("hooks", []), list) for group in groups)


def hooks_with_ours(data):
    """Los `hooks` de `data` con exactamente una entrada propia y al día por evento."""
    hooks = copy.deepcopy(data.get("hooks", {}))
    if not isinstance(hooks, dict):
        raise ValueError("`hooks` no es un objeto")
    wanted = {"type": "command", "command": command("hook"), "timeout": 5}
    for event, matcher in EVENTS.items():
        groups = hooks.get(event, [])
        if not valid_groups(groups):
            raise ValueError(f"`hooks.{event}` no tiene la forma esperada")
        found = False
        result = []
        for group in groups:
            entries = []
            for entry in group.get("hooks", []):
                if not is_ours(entry):
                    entries.append(entry)
                elif not found:
                    entries.append(dict(wanted))
                    found = True
            if entries or not group.get("hooks"):
                result.append({**group, "hooks": entries} if "hooks" in group else group)
        if not found:
            group = {"matcher": matcher} if matcher else {}
            result.append({**group, "hooks": [dict(wanted)]})
        hooks[event] = result
    return hooks


def has_old_hooks(data):
    hooks = data.get("hooks", {})
    return isinstance(hooks, dict) and any(
        mentions(entry, OLD_APP)
        for groups in hooks.values() if valid_groups(groups)
        for group in groups for entry in group.get("hooks", []))


def hooks_without_ours(data):
    hooks = data.get("hooks", {})
    if not isinstance(hooks, dict):
        raise ValueError("`hooks` no es un objeto")
    result = {}
    for event, groups in hooks.items():
        if not valid_groups(groups) or not any(is_ours(e) for g in groups for e in g.get("hooks", [])):
            result[event] = groups
            continue
        kept = []
        for group in groups:
            entries = [entry for entry in group.get("hooks", []) if not is_ours(entry)]
            if len(entries) == len(group.get("hooks", [])):
                kept.append(group)
            elif entries:
                kept.append({**group, "hooks": entries})
        if kept:
            result[event] = kept
    return result


# --- línea de estado ---

def statusline_state(data):
    if "statusLine" not in data:
        return "ninguna"
    return "nuestra" if is_ours(data["statusLine"]) else "ajena"


def forget(previous):
    if os.path.exists(previous):
        os.remove(previous)


def ours_line(base):
    return {**base, "type": "command", "command": command("statusline")}


def statusline(action, path, data, previous):
    current = statusline_state(data)
    if action == "statusline-chain" and current == "ajena":
        original = data["statusLine"]
        if not (isinstance(original, dict) and original.get("type") == "command"
                and isinstance(original.get("command"), str)):
            print("la statusLine actual no es un comando: no la toco", file=sys.stderr)
            return 1
        # Primero se guarda la original: si algo falla, settings.json sigue igual.
        write(previous, original, 0o600)
        data["statusLine"] = ours_line(original)
        save(path, data)
        print("línea de estado envuelta: la tuya se sigue mostrando")
    elif action in ("statusline-add", "statusline-chain"):
        if current == "ajena":
            print("ya hay otra statusLine: no la toco", file=sys.stderr)
            return 3
        if current == "ninguna":
            forget(previous)  # una copia antigua se ejecutaría sin que nadie la pidiera
        wanted = ours_line(data.get("statusLine", {}))
        if data.get("statusLine") != wanted:
            data["statusLine"] = wanted
            save(path, data)
        print("línea de estado configurada")
    elif current == "nuestra":
        try:
            original = load(previous)
        except (OSError, ValueError):
            print(f"no pude leer {previous}: no se restaura la línea anterior", file=sys.stderr)
            original = {}
        if original:
            data["statusLine"] = original
        else:
            del data["statusLine"]
        save(path, data)
        forget(previous)
        print("línea de estado anterior restaurada" if original else "línea de estado quitada")
    return 0


def main(arguments):
    simple = ("hooks-state", "hooks-add", "hooks-remove", "statusline-state")
    chained = ("statusline-add", "statusline-chain", "statusline-remove")
    action = arguments[0] if arguments else ""
    if not (action in simple and len(arguments) == 2 or action in chained and len(arguments) == 3):
        print(__doc__, file=sys.stderr)
        return 2
    path = arguments[1]
    try:
        data = load(path)
        if action == "statusline-state":
            print(statusline_state(data))
        elif action in chained:
            return statusline(action, path, data, arguments[2])
        elif action == "hooks-state":
            if has_old_hooks(data):
                print("anteriores")
            else:
                print("completos" if hooks_with_ours(data) == data.get("hooks") else "faltan")
        elif action == "hooks-add":
            hooks = hooks_with_ours(data)
            if hooks != data.get("hooks"):
                data["hooks"] = hooks
                save(path, data)
            print("hooks configurados")
        else:
            hooks = hooks_without_ours(data)
            if hooks != data.get("hooks", {}):
                if hooks:
                    data["hooks"] = hooks
                else:
                    del data["hooks"]
                save(path, data)
            print("hooks quitados")
    except (OSError, ValueError) as error:
        print(f"no pude usar {path}: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
