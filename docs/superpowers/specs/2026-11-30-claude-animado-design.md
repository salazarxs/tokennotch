# Touch Bar: elegir sesión, Claude animado y uso de tokens

Fecha: 2026-11-30. Estado: aprobado.

## Contexto

La app `touchbar-addon` (Swift, macOS 13.7.8, MacBook Pro 2017 Intel) ya está instalada
y funcionando. Tiene un botón de color en la Control Strip y, al tocarlo, una fila con
una entrada por sesión de Claude Code que solo lleva a su terminal. Los hooks escriben
`~/.touchbar-addon/sessions/<id>.json`. El usuario la probó y dijo que "solo mueve entre
ventanas": quiere ver qué hace Claude y cuánto gasta.

Lo que pide ahora:
1. Elegir entre las sesiones activas de Claude Code.
2. Una animación de Claude "moviéndose o cocinando" mientras trabaja. **Eligió un personaje pixel-art.**
3. El uso de tokens y el de la "sesión actual". **Eligió: el contexto (124k/200k) y el % del
   límite de 5 h (más el semanal).** No quiere el total acumulado de la conversación.

Este diseño reemplaza al corto que quedó sin aprobar
(`docs/superpowers/specs/2026-11-30-uso-y-actividad-design.md`).

## Cómo se ve

**Control Strip (siempre visible):** `[ ▟█▙ 34% ]`
- El personaje refleja la sesión más urgente.
- El número es el % usado del límite de 5 h. Sin ese dato, se muestra el % de contexto de
  la sesión más urgente. `trayMetric` en `config.json` invierte esa preferencia.
- Si el personaje y el número no caben juntos, gana el número y el personaje queda en la barra.

**Barra al tocar (una fila, una sesión):**
```
[✕] [● touchbar-addon ▾ +1⚠] ▟█▙ Cocinando… 1m12s · Bash: swift build │ ctx 124k/200k │ sesión 34% ↻14:20 │ sem 12% [🗑]
```
- **Elegir sesión:** al tocar el nombre, la barra pasa a mostrar la lista de sesiones, cada
  una con su punto de color, el proyecto y el estado, más un botón `←`. Se toca una para
  elegirla. Con una sola sesión no aparece `▾`.
- **Qué sesión se muestra:** la elegida se mantiene mientras exista. Al abrir la barra, una
  sesión que acaba de empezar a esperar tiene prioridad. `+N⚠` avisa cuántas otras esperan.
- Tocar la actividad lleva a la terminal de esa sesión (igual que hoy: activa la app).
- Lo que falte se muestra como `—`. Las cifras de límites con más de 15 min se ven grises, y
  una ventana con `resets_at` pasado no se muestra.
- Si no cabe todo, el orden para recortar es: primero se acorta la actividad (puntos
  suspensivos al final); después desaparecen `sem`, `↻` y `/200k`.
- La barra **ya no se abre sola** (`autoExpandOnAttention` pasa a `false` por defecto),
  porque mientras está abierta no hay tecla Esc. Se puede reactivar.

**El personaje:** un bicho original de pixel-art, de color terracota (#D97757), de unos 14×14 px a 2 pt por píxel.

| Estado | Pose | Texto |
|---|---|---|
| Trabajando, pensando | revuelve una sartén | `Cocinando… 1m12s` (el verbo cambia cada 4 s) |
| Trabajando con herramienta | camina | `Bash: swift build` |
| Te espera | levanta la mano, `!` | `Te pide permiso: Bash` |
| Listo | salta una vez (0,8 s) y queda quieto | `Listo` |
| Inactiva | duerme con `z z` (sin animación) | `Inactiva` |

- Verbos: Cocinando, Horneando, Cavilando, Rumiando, Tramando, Amasando, Destilando…
  Cada sesión los recorre en un orden fijo, calculado a partir de su id.
- Corre a unos 8 fps solo mientras se ve algo animado. Se pausa cuando la pantalla duerme.
  `animate: false` lo apaga.

## Enfoques

| Enfoque | | Por qué |
|---|---|---|
| **Ampliar la app actual. La actividad sale de los hooks y los tokens y límites de la línea de estado oficial.** | **Elegido** | Reusa lo que funciona y no toca credenciales ni red. Es la única fuente del límite de 5 h |
| Leer el historial de la conversación | Descartado | No da el límite de 5 h, y el usuario no quiere el total acumulado |
| BetterTouchTool o MTMR con scripts | Descartado | No animan un personaje propio y obligan a abandonar la app |
| API de uso con las credenciales | Descartado | Invasivo y depende de la red |

## Datos confirmados (binario de Claude Code 2.1.332)

- `context_window.total_input_tokens` = input + cache_creation + cache_read de la última
  llamada. Es decir, el **contexto actual**, no un acumulado.
- `rate_limits.five_hour` y `rate_limits.seven_day` traen `used_percentage` y
  `resets_at` (segundos epoch). Solo llegan con Pro, Max o Ultra, y después de la primera
  respuesta.
- La línea de estado corre al empezar, con cada mensaje de Claude y después de `/compact`.
  No se ejecuta con `-p` y queda en blanco hasta que se acepta la confianza del espacio de trabajo.

## Implementación

**Núcleo (`Sources/TouchbarAddonCore`, probado con CoreChecks)**
1. `Paths.swift`: agregar `usage/`, `limits.json` y `usage.lock`.
2. `Session.swift`: agregar `activity: String?` y `turnStartedAt: Date?`, ambos opcionales
   para que los archivos viejos se sigan leyendo. `HookEvent.swift`: agregar `activity`,
   calculado en `decode` a partir de `tool_input`.
3. `SessionReducer.swift`: `UserPromptSubmit` fija `turnStartedAt`; `SessionStart` lo
   borra, salvo cuando viene de `compact`. `PreToolUse` y `PermissionRequest` fijan
   `activity`; `PostToolUse` la limpia, y eso se muestra como "Pensando". `detail` sigue igual.
4. `Activity.swift` (nuevo):
   - `ActivitySummary.summarize(tool:input:)`: Bash → el comando; Edit, Write y Read → el
     nombre del archivo; Grep y Glob → el patrón; Task y Agent → la descripción; WebFetch →
     el host; MCP → `servidor: herramienta`. Junta espacios y saltos de línea y corta en 40
     caracteres.
   - `Whimsy.verb(seed:at:)`, con la semilla en la suma de los caracteres del id (no `hashValue`).
   - `Elapsed.format`: `45s`, `1m12s`, `1h03m`.
5. `Usage.swift` (nuevo): `SessionUsage`, `LimitWindow` y `Limits`.
   - `StatuslineInput.decode`: tolera `null` y acepta fechas en número o ISO.
   - `Limits.merge`: con el mismo `resets_at` queda el % mayor; si cambia, queda el más
     nuevo. Si no llegan `rate_limits`, no se borra nada.
   - `StatuslineText.line`: genera `ctx 62% · 5h 34% · sem 12%`.
6. `UsageFiles.swift` (nuevo, mismo patrón que `SessionFiles`):
   - Escrituras atómicas y carpeta con permisos 700.
   - La mezcla de `limits.json` va bajo `usage.lock`, con `LOCK_NB` y reintentos de hasta
     ~100 ms. Si sigue ocupado, se salta la escritura en vez de bloquear.
   - `SessionEnd` y 🗑 borran también `usage/<id>.json`.
7. `Presentation.swift`: `TokenFormat` (`950`, `124k`, `1.2M`), `PercentText` (`—`),
   `ResetText` (`↻HH:mm`) y `BarText.activity`.
8. `Selection.swift` (nuevo): `SessionSelection.resolve(current:visible:openingBar:)`.
9. `Sprite.swift` (nuevo):
   - Los cuadros se guardan como grillas `[String]` con una paleta.
   - `Pose`: stir, walk, wave, jump, still y sleep.
   - `SpriteClock.frame(state:toolRunning:since:now:)` devuelve la pose, el índice del
     cuadro y si está animando.
10. `Config.swift`: agregar `trayMetric` (`"5h"` o `"context"`) y `animate`, y cambiar el
    valor por defecto de `autoExpandOnAttention` a `false`.

**App (`Sources/TouchbarAddon`)**
1. `main.swift`: `statusline` va a `StatuslineCommand.run()`. Cualquier otro argumento hace
   `exit(0)`, porque hoy un subcomando desconocido abre una segunda instancia de la app.
2. `StatuslineCommand.swift` (nuevo): lee stdin, escribe los archivos e imprime una línea.
   Nunca escribe en stderr y siempre sale con 0.
3. `SpriteRenderer.swift` (nuevo): dibuja cada píxel con `NSRect` dentro de un
   `NSImage(size:flipped:drawingHandler:)` y guarda una caché por pose y cuadro.
4. `SessionStore.swift`: vigilar `sessions/`, `usage/` y la raíz, y exponer `usage[id]` y `limits`.
5. `TouchBarController.swift` (el cambio grande):
   - Tray: botón con imagen y título.
   - Barra: cerrar, selector, actividad (sprite, verbo, tiempo y texto), ctx, 5h, sem y limpiar.
   - Modo lista para elegir sesión, cambiando `defaultItemIdentifiers`.
   - Un solo timer de animación. En cada cuadro cambia solo la imagen y los textos, sin
     rehacer las vistas.

**Scripts**
- `hook-test.sh`: agregar una sección para `statusline`.
  - Payload completo: stdout exacto, stderr vacío y salida 0.
  - Con `null` o sin `rate_limits`, `limits.json` no se toca.
  - Entrada vacía o corrupta: sale con 0.
  - 40 ejecuciones en paralelo: el JSON queda válido y con el % mayor.
  - Tiempo medio menor a 50 ms.
  - `tool_input` → `activity`.
  - `SessionEnd` borra el uso.
- `install.sh`: agregar `statusLine` a `~/.claude/settings.json`.
  - Usa `python3 -I` y guarda antes un respaldo `settings.json.bak-<fecha>`.
  - Pregunta solo si hay TTY, o acepta `--statusline` / `--no-statusline`.
  - Nunca pisa una `statusLine` ajena, y `--uninstall` solo quita la suya.
  - Comando: `B="$HOME/Applications/TouchbarAddon.app/Contents/MacOS/TouchbarAddon"; [ -x "$B" ] && "$B" statusline; exit 0`

**Orden:**
1. Prueba rápida de cuánto ancho admite el ítem de la Control Strip y de si se redibuja a 8 fps.
   Eso decide cómo se ve el tray.
2. El núcleo, con pruebas primero.
3. El subcomando `statusline` y `hook-test.sh`.
4. El sprite.
5. El controlador.
6. `install.sh`.

Antes de empezar, el diseño se guarda en
`docs/superpowers/specs/2026-11-30-claude-animado-design.md` y el anterior se marca como reemplazado.

## Verificación

1. `scripts/build.sh test`: todas las comprobaciones en verde (las 55 actuales más las nuevas).
2. `scripts/hook-test.sh`: OK, incluida la sección de `statusline`.
3. `scripts/install.sh`, y aprobar el cambio de `statusLine` cuando lo pregunte.
4. Touch Bar real: `screencapture -b <scratchpad>/tb.png` con la barra cerrada, abierta y en
   la lista de sesiones. Revisar que la fila quepa y que el sprite se vea nítido.
5. CPU mientras una sesión trabaja, con `top -pid $(pgrep -x TouchbarAddon) -l 10 -s 2 -stats cpu`,
   más `TouchBarServer` y `ControlStrip`. Objetivo: menos del 2 %; si no se cumple, bajar a 4 fps.
6. De punta a punta, en un `claude` interactivo:
   - `limits.json` coincide con `/usage`;
   - después de `/compact`, ctx muestra `—`;
   - un permiso muestra la mano y "Te pide permiso";
   - la lista funciona con 2 sesiones;
   - tocar la actividad trae la terminal;
   - ✕ siempre cierra la barra.
7. Ver si las sesiones de VS Code muestran `—`. Si es así, queda anotado como límite conocido.

## Decisiones mías para revisar

- El número del tray es el % del límite de 5 h, y no el contexto.
- La barra deja de abrirse sola.
- Cuando no cabe todo, el número gana sobre el personaje en el tray.
- La pose "camina" con herramienta en curso y "revuelve" mientras piensa.
- Se cambia `~/.claude/settings.json` para agregar la línea de estado, con respaldo y con tu
  confirmación en el instalador.

## Notas de implementación (2026-11-30)

- La Control Strip da un ancho fijo de ~56 pt: personaje (1,5 pt por píxel) y porcentaje van
  en una sola imagen, y caben los dos.
- Mientras piensa se muestra solo `Verbo… tiempo`, sin la palabra "Pensando".
- La lista de sesiones alterna vistas dentro del mismo ítem de la barra.
- Se agregó `Session.finishedAt` para que el salto ocurra una sola vez.
- El contenido de la barra no debe forzar un ancho: si pide más del disponible, macOS oculta
  el ítem entero. Sin restricción ocupa los 925 pt libres.
- Consumo medido con la barra cerrada y una sesión trabajando: ~1 % de CPU a 8 fps.
- Pruebas: `scripts/build.sh test`, `scripts/hook-test.sh` (requiere `scripts/build.sh app`)
  y `scripts/settings-test.sh`.

Límites conocidos:
- Tras aprobar un permiso, la sesión sigue como "te espera" hasta que termina la herramienta.
- Una sesión cuya terminal se cierra sin avisar puede seguir "trabajando" (y animada) hasta
  que vence por `hideIdleAfterMinutes`.
- Sin comprobar: sesiones de VS Code o de la app de escritorio, y el contexto tras `/compact`.
