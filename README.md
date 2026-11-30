# tokenNotch

**Mira qué hacen tus sesiones de [Claude Code](https://claude.com/claude-code) y cuánto llevas
de tus límites de uso, desde la barra de menú de macOS (y la Touch Bar, si tu Mac la tiene).**

**También sirve para Claude Desktop:** muestra las sesiones locales de la pestaña Code, además de
las de la terminal ([qué se ve y qué no](#claude-desktop)).

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/img/panel-oscuro.png">
    <img src="docs/img/panel-claro.png" width="360"
         alt="Panel de tokenNotch: tres sesiones con su actividad y contexto, y las barras de uso de la sesión y de la semana">
  </picture>
</p>

<p align="center">
  <img src="docs/img/barra-de-menu.png" width="82" alt="Botón en la barra de menú: el personaje y 46% en naranja">
</p>

<p align="center">
  <img src="docs/img/touch-bar.png" width="100%"
       alt="Touch Bar: la sesión api-pagos pide permiso; a la derecha, su contexto y los límites de uso">
</p>

<sub>Imágenes generadas con datos de ejemplo.</sub>

[Instalación](#instalación) · [Uso](#uso) · [Claude Desktop](#claude-desktop) ·
[Configuración](#configuración) · [Privacidad](#qué-lee-y-qué-guarda) ·
[Problemas frecuentes](#problemas-frecuentes)

Proyecto personal, sin relación oficial con Anthropic.

## Para qué sirve

Con varias sesiones de Claude Code abiertas, es fácil no darse cuenta de que una lleva rato
esperando tu permiso, o llegar al límite de uso sin haberlo visto venir. tokenNotch deja esa
información siempre a la vista:

- **Quién te necesita:** avisa cuando una sesión espera un permiso, una respuesta o que revises un plan.
- **Qué está haciendo cada una:** la herramienta en curso y cuánto tiempo lleva.
- **Cuánto contexto usa** cada sesión.
- **Cuánto llevas** del límite de 5 horas y del semanal, y cuándo se reinician.
- **Volver con un clic** a la app donde corre la sesión.

## El personaje

Un bicho pixel-art cuenta el estado de un vistazo:

| Lo que hace | Texto que lo acompaña | Qué significa |
|---|---|---|
| Revuelve una sartén | `Cocinando… 45s` | Claude está pensando (el verbo va cambiando) |
| Camina | `Destilando… 1m12s · Bash: npm test` | Está usando una herramienta |
| Levanta la mano, con un `!` | `Te pide permiso: Edit`, `Te hace una pregunta` o `Revisa el plan` | Te está esperando |
| Salta y se queda quieto | `Listo` | Terminó |
| Duerme (`z z`) | `Inactiva` | Sin nada en curso |

## Requisitos

- macOS 13 (Ventura) o posterior.
- Claude Code en la terminal, o la pestaña Code de Claude Desktop.
- Las herramientas de Apple para compilar (no hace falta Xcode completo):
  `xcode-select --install`.
- Para ver los límites de uso, una cuenta Pro, Max o Ultra. Sin ella funciona todo lo demás y
  el botón muestra el porcentaje de contexto.

La Touch Bar es opcional: en un Mac sin ella, la app vive en la barra de menú.

## Instalación

```bash
git clone https://github.com/salazarxs/tokennotch.git
cd tokennotch
scripts/install.sh
```

El instalador:

1. compila la app en tu Mac (no se descarga ningún ejecutable, así que macOS no la bloquea);
2. la copia a `~/Applications/tokenNotch.app` y hace que arranque al iniciar sesión;
3. **te pregunta antes de tocar** `~/.claude/settings.json`, y guarda un respaldo antes de
   cada cambio.

Responde `s` para aceptar; con cualquier otra respuesta se entiende que no.

| Pregunta | Para qué sirve | Si dices que no |
|---|---|---|
| Hooks | ver las sesiones y qué hacen | no aparece ninguna sesión |
| Línea de estado | contexto y límites de uso | se ven como `—` |
| Envolver tu línea de estado (si ya tienes una) | conservar la tuya y sumar la de la app | la tuya queda igual y no hay contexto ni límites |

Si no tenías línea de estado y aceptas, verás una nueva dentro de Claude Code, del estilo
`ctx 62% · 5h 34% · sem 12%`.

Para aceptar todo sin preguntas: `scripts/install.sh --si`. También puedes decidir cada cosa
con `--hooks`, `--statusline` y `--envolver` (o `--no-hooks`, `--no-statusline` y
`--no-envolver`). Si usas `CLAUDE_CONFIG_DIR`, el instalador lo respeta.

**La primera vez:** busca el personaje en la barra de menú. Las sesiones que ya tenías abiertas
aparecen con su siguiente actividad, y las cifras de uso llegan cuando Claude responde.

### Actualizar

Dentro de la carpeta del proyecto:

```bash
git pull
scripts/install.sh
```

Si tenías la versión anterior, llamada TouchbarAddon, el instalador la reemplaza y conserva tu
configuración.

## Uso

### Barra de menú

El botón muestra el personaje y un porcentaje (por defecto, el del límite de 5 horas).
Refleja la sesión más urgente:

- **texto naranja:** esa sesión te está esperando;
- **`⚠`:** te espera otra sesión;
- **texto gris:** la cifra tiene más de 15 minutos.

Al hacer clic se abre el panel:

- **clic en una sesión:** trae al frente la app donde corre (Terminal, iTerm2, Warp, Ghostty,
  VS Code…); no elige la ventana ni la pestaña;
- **📌:** el botón de la barra muestra esa sesión en vez de la más urgente;
- **Limpiar terminadas:** quita de la lista las sesiones listas o inactivas;
- **Salir:** cierra la app hasta que la abras otra vez
  (`open ~/Applications/tokenNotch.app`) o vuelvas a iniciar sesión.

En los límites, `↻` indica cuándo se reinician.

### Touch Bar

- Toca el personaje de la Control Strip para abrir la barra.
- Toca el **nombre** para cambiar de sesión.
- Toca la **actividad** para ir a la app donde corre.
- **✕** cierra la barra y la **papelera** limpia las sesiones terminadas.

## Claude Desktop

No hay que instalar nada aparte: según la documentación de Claude Code, las sesiones locales de
la pestaña Code ejecutan los mismos hooks que la terminal. Usa el mismo instalador y acepta los
hooks.

| Dónde | ¿Aparece en tokenNotch? |
|---|---|
| Pestaña Code, sesión local | Sí: la sesión y lo que está haciendo |
| Pestaña Code, sesión en la nube o por SSH | No: no usan la configuración de tu Mac |
| Chats normales | No |

- **Contexto y límites de uso:** llegan por la línea de estado, y la documentación no dice que
  Desktop la ejecute. El contexto de esas sesiones probablemente se vea como `—`, y los límites
  se actualizan desde las sesiones de terminal.
- **Clic en una sesión:** como mucho trae Claude Desktop al frente; no abre esa sesión.

> El soporte de Claude Desktop todavía no se ha probado en la práctica. Si algo no coincide con
> lo anterior, abre un _issue_.

## Configuración

No hace falta configurar nada. Si quieres cambiar algo, crea `~/.tokennotch/config.json`; estos
son los valores por defecto:

```json
{
  "trayMetric": "5h",
  "animate": true,
  "showToolName": true,
  "menuBar": true,
  "touchBar": null,
  "terminalApp": null,
  "autoExpandOnAttention": false,
  "hideIdleAfterMinutes": 720
}
```

| Clave | Qué hace |
|---|---|
| `trayMetric` | porcentaje del botón: `"5h"` (límite de 5 horas) o `"context"` (contexto) |
| `animate` | `false` deja el personaje quieto |
| `showToolName` | `false` oculta herramientas y comandos |
| `menuBar` | `false` quita el ícono de la barra de menú (solo si hay Touch Bar) |
| `touchBar` | `true` o `false` fuerza la Touch Bar; con `null`, se detecta por el modelo |
| `terminalApp` | nombre o identificador de la app a la que ir al elegir una sesión; con `null`, se detecta |
| `autoExpandOnAttention` | abre la barra de la Touch Bar cuando Claude espera (mientras está abierta no hay tecla Esc) |
| `hideIdleAfterMinutes` | oculta las sesiones sin actividad en ese tiempo; `0` no oculta ninguna |

Los cambios se aplican solos, salvo `menuBar` y `touchBar`, que necesitan reiniciar la app:

```bash
launchctl kickstart -k gui/$(id -u)/local.tokennotch
```

## Cómo funciona

tokenNotch no consulta ninguna API: Claude Code le entrega los datos con dos mecanismos
propios, los hooks y la línea de estado. Por eso el instalador pide cambiar `settings.json`.

```mermaid
flowchart LR
    CC["Claude Code"] -->|"hooks"| H["tokenNotch hook"]
    CC -->|"línea de estado"| S["tokenNotch statusline"]
    H -->|"estado y actividad"| D[("~/.tokennotch")]
    S -->|"contexto y límites"| D
    D --> A["App tokenNotch"]
    A --> M["Barra de menú"]
    A --> T["Touch Bar"]
```

## Qué lee y qué guarda

Todo queda en tu Mac; la app no usa la red ni tus credenciales.

- Los hooks guardan en `~/.tokennotch/` el estado de cada sesión, la carpeta del proyecto,
  el aviso que muestra Claude Code cuando te espera y un resumen de 40 caracteres de la
  herramienta en curso. **Ese resumen puede incluir parte de un comando**, también algo sensible;
  la carpeta solo la puede leer tu usuario.
- La línea de estado guarda el contexto de cada sesión y los límites de uso.
- No guarda lo que escribes ni lo que responde Claude, y no lee el historial de tus sesiones.

## Problemas frecuentes

**No veo el ícono.** En pantallas con muesca o con muchos íconos, macOS puede esconderlo.
Comprueba que la app está en marcha y revisa su registro:

```bash
launchctl print gui/$(id -u)/local.tokennotch | grep state
cat ~/.tokennotch/app.log
```

**No aparece ninguna sesión.** Ejecuta `scripts/install.sh --hooks` y haz algo en una sesión de
Claude Code. Si sigue sin aparecer, ciérrala y ábrela otra vez.

**El contexto o los límites se ven como `—`.**

- Ejecuta `scripts/install.sh --statusline` (o `--envolver` si ya tenías una línea de estado).
- Las cifras llegan cuando Claude responde; en una carpeta nueva, primero hay que aceptar la
  confianza que pide Claude Code. Las ejecuciones con `claude -p` no las envían.
- Los límites solo existen en cuentas Pro, Max o Ultra, y desaparecen cuando se reinicia su
  periodo, hasta que llega un dato nuevo.

**La app se quedó rara.** Reiníciala:

```bash
launchctl kickstart -k gui/$(id -u)/local.tokennotch
```

## Desinstalar

Dentro de la carpeta del proyecto:

```bash
scripts/install.sh --uninstall
```

Quita la app, sus hooks y su línea de estado (restaura la tuya si la había envuelto).
Los datos quedan en `~/.tokennotch/`; puedes borrar esa carpeta.

## Límites conocidos

- Probada solo en un MacBook Pro Intel con Touch Bar y macOS 13. Compila para chips Apple, pero
  falta probarla en ellos, en versiones más nuevas de macOS, en Mac sin Touch Bar y en
  pantallas con muesca.
- Después de aprobar un permiso, la sesión sigue como "te espera" hasta que termina la herramienta.
- Una sesión cuya terminal se cierra de golpe puede seguir como "trabajando" hasta que vence.
- No está comprobado qué datos entregan las sesiones de VS Code ni las de Claude Desktop.
- La detección de Touch Bar usa una lista de modelos.
- La Touch Bar se maneja con funciones privadas de macOS, que Apple podría cambiar.
- La interfaz está solo en español.

## Desarrollo

Swift y AppKit, sin dependencias externas.

| Carpeta | Contenido |
|---|---|
| `Sources/TokenNotchCore` | la lógica, sin interfaz: sesiones, uso, textos y personaje |
| `Sources/CoreChecks` | las pruebas de esa lógica |
| `Sources/TokenNotch` | la app (barra de menú y Touch Bar) y los subcomandos `hook` y `statusline` |
| `scripts` | compilación, instalación y pruebas |
| `docs/superpowers/specs` | los documentos de diseño |

```bash
scripts/build.sh test      # pruebas del núcleo
scripts/build.sh app       # compila el binario en build/tokenNotch
scripts/bundle.sh          # genera build/tokenNotch.app
scripts/hook-test.sh       # hooks y línea de estado (tras `build.sh app`)
scripts/settings-test.sh   # cambios en settings.json, sobre archivos temporales
scripts/install-test.sh    # instalador, en una carpeta personal falsa
```

Se compila directamente con `swiftc` porque Swift Package Manager falla con solo las Command
Line Tools 14.3. Para probar sin tocar tus datos, define `TOKENNOTCH_HOME` con otra carpeta
al ejecutar el binario.

## Licencia

[MIT](LICENSE).
