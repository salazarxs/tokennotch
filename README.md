# tokenNotch

Tus sesiones de [Claude Code](https://claude.com/claude-code) en la barra de menú de macOS
(y en la Touch Bar, si tu Mac la tiene):

- un personaje pixel-art que camina, cocina, te avisa cuando Claude espera y duerme cuando no hace nada;
- qué está haciendo cada sesión y cuánto contexto lleva;
- el uso del límite de 5 horas y del semanal;
- un clic para volver a la terminal de la sesión.

Proyecto personal, sin relación oficial con Anthropic.

## Requisitos

- macOS 13 (Ventura) o posterior.
- Las herramientas de Apple para compilar: `xcode-select --install`.
- Claude Code.
- Los límites de uso solo llegan a cuentas Pro, Max o Ultra.

## Instalar

Descarga o clona esta carpeta y, dentro de ella:

```bash
scripts/install.sh
```

Compila en tu Mac, copia la app a `~/Applications`, la arranca al iniciar sesión y **te pregunta
antes de tocar** `~/.claude/settings.json` (siempre guarda un respaldo):

| Pregunta | Para qué sirve | Si dices que no |
|---|---|---|
| Hooks | ver las sesiones y qué hacen | no aparece ninguna sesión |
| Línea de estado | tokens y límites de uso | se ven como `—` |
| Envolver tu línea de estado (si ya tienes una) | conservar la tuya y sumar la de la app | la tuya queda igual y no hay tokens ni límites |

`scripts/install.sh --si` acepta todo. Para actualizar, vuelve a ejecutar el instalador.
Si usas `CLAUDE_CONFIG_DIR`, el instalador lo respeta.

Antes se llamaba TouchbarAddon: el instalador reemplaza esa versión, conserva tu configuración
y actualiza sus hooks y su línea de estado sin volver a preguntar.

## Usar

**Barra de menú:** el personaje y un porcentaje (por defecto, el del límite de 5 horas).
Un `⚠` indica que otra sesión te espera. Al hacer clic se abre el panel:

- clic en una sesión: va a su terminal;
- 📌: el botón de la barra muestra esa sesión en vez de la más urgente;
- **Limpiar terminadas** y **Salir**. Para volver a abrirla: `~/Applications/tokenNotch.app`.

**Touch Bar:** toca el personaje de la Control Strip para abrir la barra; toca el nombre para
cambiar de sesión y la actividad para ir a su terminal.

## Configurar

Opcional, en `~/.tokennotch/config.json`:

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
| `trayMetric` | porcentaje del botón: `"5h"` o `"context"` |
| `animate` | `false` deja el personaje quieto |
| `showToolName` | `false` oculta herramientas y comandos |
| `menuBar` | `false` quita el ícono de la barra de menú (solo si hay Touch Bar) |
| `touchBar` | `true` o `false` fuerza la Touch Bar; sin valor, se detecta por el modelo |
| `terminalApp` | app a la que ir al elegir una sesión; sin valor, se detecta |
| `autoExpandOnAttention` | abre la barra de la Touch Bar cuando Claude espera |
| `hideIdleAfterMinutes` | oculta sesiones sin actividad; `0` no oculta ninguna |

`menuBar` y `touchBar` se aplican al reiniciar la app:
`launchctl kickstart -k gui/$(id -u)/local.tokennotch`.

## Qué lee y qué guarda

Todo queda en tu Mac; la app no usa la red ni tus credenciales.

- Los hooks guardan en `~/.tokennotch/` el estado de cada sesión, la carpeta del proyecto,
  el aviso que muestra Claude Code cuando te espera y un resumen de 40 caracteres de la
  herramienta en curso. **Ese resumen puede incluir parte de un comando**, también algo sensible;
  la carpeta solo la puede leer tu usuario.
- La línea de estado guarda el contexto de cada sesión y los límites de uso.
- No guarda lo que escribes ni lo que responde Claude, y no lee el historial de tus sesiones.

## Desinstalar

```bash
scripts/install.sh --uninstall
```

Quita la app, sus hooks y su línea de estado (restaura la tuya si la había envuelto).
Los datos quedan en `~/.tokennotch/`; puedes borrar esa carpeta.

## Claude Desktop

Sin probar; esto es lo que cabe esperar según la documentación de Claude Code.

| Dónde | ¿Aparece? |
|---|---|
| Chats normales | No: no tienen hooks ni línea de estado |
| Pestaña Code, sesión local | Sí, la sesión y lo que hace; el contexto probablemente como `—` |
| Pestaña Code, sesión en la nube o por SSH | No: los hooks corren fuera de tu Mac |

Los límites de uso solo se actualizan desde una sesión de terminal. El clic en una sesión de
Desktop, como mucho, trae Claude Desktop al frente; no abre esa sesión.

## Límites conocidos

- Probada solo en un MacBook Pro Intel con Touch Bar y macOS 13. En chips Apple, versiones
  más nuevas de macOS, Mac sin Touch Bar y pantallas con muesca falta comprobarla.
- En pantallas con muesca y muchos íconos, macOS puede esconder el de la app.
- Después de aprobar un permiso, la sesión sigue como "te espera" hasta que termina la herramienta.
- Una sesión cuya terminal se cierra de golpe puede seguir como "trabajando" hasta que vence.
- No está comprobado qué datos entregan las sesiones de VS Code ni las de Claude Desktop.
- La detección de Touch Bar usa una lista de modelos.
- La Touch Bar se maneja con funciones privadas de macOS, que Apple podría cambiar.

## Desarrollo

```bash
scripts/build.sh test      # pruebas del núcleo
scripts/build.sh app       # compila la app
scripts/hook-test.sh       # hooks y línea de estado (tras `build.sh app`)
scripts/settings-test.sh   # cambios en settings.json, sobre archivos temporales
scripts/install-test.sh    # instalador, en una carpeta personal falsa
```
