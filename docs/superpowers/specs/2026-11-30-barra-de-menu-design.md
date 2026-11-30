# Barra de menú: sesiones, personaje y uso de tokens en cualquier Mac

Fecha: 2026-11-30. Estado: aprobado.

## Contexto

La app `touchbar-addon` ya funciona en la Touch Bar de este MacBook Pro 2017
(`MacBookPro14,3`, Intel, macOS 13.7.8). El usuario quiere la misma integración en la
**barra de menú** (junto al wifi y la hora), para los MacBook sin Touch Bar. La usarán
**él en este Mac y otras personas**.

Decidido por el usuario:
- **Vista compacta + panel**: arriba solo el personaje y el porcentaje; al hacer clic, un
  panel con todas las sesiones. Clic en una lleva a su terminal. El botón refleja la más
  urgente, o la que se fije.
- **Reparto desde el código**: bajan el proyecto y un instalador compila en su Mac.

Es la misma app, no una segunda: el núcleo (sesiones, uso, textos, personaje) no depende de
la Touch Bar y se reutiliza.

## Cómo se ve

```
Barra de menú:   …  [personaje 46%]  wifi  batería  lun 30 13:32
                         │ clic
  ┌───────────────────────────────────────────┐
  │ [p] touchbar-addon           ctx 273k/1M 📌│
  │     Cocinando… 1m12s · Bash: swift build  │
  │ [p] client                   ctx 294k/1M 📌│
  │     Te pide permiso: Bash                 │
  ├───────────────────────────────────────────┤
  │ Sesión  █████░░░░░  46%  ↻17:10           │
  │ Semana  ████░░░░░░  41%  ↻mié 03:00       │
  ├───────────────────────────────────────────┤
  │ Limpiar terminadas                  Salir │
  └───────────────────────────────────────────┘
```

- **Botón:** personaje a 1,5 pt por píxel (21 pt de alto) y porcentaje, con `trayMetric`
  como hoy. Texto naranja si la sesión mostrada espera; `⚠` si espera **otra**.
- **Qué sesión refleja:** la fijada con 📌 mientras exista; si no, la más urgente.
- **Filas:** personaje animado, proyecto, contexto y actividad. Con muchas sesiones, el
  panel se desplaza.
- **Límites:** barras; cifra gris si tiene más de 15 min, `—` si venció o no hay datos
  (con la nota "Sin datos de uso todavía").
- **Salir** deja la app cerrada hasta volver a abrirla.

## Enfoques

| Reparto | | Por qué |
|---|---|---|
| **Desde el código** | **Elegido** | Sin avisos de seguridad ni pagos; compila para cada chip |
| Paquete compilado sin firma | Descartado | macOS lo bloquea la primera vez |
| Firmado y notarizado | Descartado | Requiere cuenta de pago |

Para la app: una sola (elegida). Una segunda app duplicaría código; un plugin de SwiftBar
no permite el panel animado y obliga a instalar otra herramienta.

## Implementación

**Núcleo (`Sources/TouchbarAddonCore`, pruebas primero en CoreChecks)**
1. `Surfaces.swift` (nuevo): lista cerrada de modelos con Touch Bar (`MacBookPro13,2`,
   `13,3`, `14,2`, `14,3`, `15,1`–`15,4`, `16,1`–`16,4`, `17,1`, `Mac14,7`) y qué
   superficies se activan según modelo y configuración.
2. `Config.swift`: `menuBar` (por defecto `true`) y `touchBar` (`nil` = detectar).
3. `MenuBarModel.swift` (nuevo): sesión mostrada, fijado, porcentaje (reusa
   `TrayText.percent`), aviso de otra en espera, filas del panel (reusa `BarText.activity`
   y `BarText.context`) y filas de límites.
4. `BarText.swift`: hora de reinicio semanal con día (`↻mié 03:00`).
5. `Sprite.swift`: `SpriteClock.frame(for: Session?, …)`, hoy repetible desde
   `TouchBarController.frame(for:)`.

**App (`Sources/TouchbarAddon`)**
1. `AppDelegate.swift`: instala la barra de menú y, solo si hay Touch Bar y sus APIs, el
   `TouchBarController`. Ya no sale con error sin Touch Bar. Si ya hay otra instancia, se cierra.
2. `SessionStore.swift`: varios observadores en vez de un solo `onChange`.
3. `MenuBarController.swift` (nuevo): `NSStatusItem`, `NSPopover` y un temporizador que
   corre solo mientras algo cambia; se pausa con la pantalla dormida.
4. `SessionPanelView.swift` (nuevo): filas, barras de límites y pie. Activa la terminal con
   `TerminalResolver` y `TerminalActivator`.
5. `SpriteRenderer.swift`: en barra de menú clara, el blanco del dibujo pasa a gris.
6. `StatuslineCommand.swift`: si se guardó una línea de estado previa, la ejecuta con la
   misma entrada y muestra su salida (límite de tiempo), además de guardar las cifras.

**Instalación (para otras personas)**
1. `scripts/claude-settings.py` (amplía y reemplaza `statusline-settings.py`):
   - **hooks**: hoy el instalador no los configura. Agrega los 10 eventos (con
     `matcher: "*"` en los cuatro de herramientas y `timeout: 5`) sin tocar los ajenos,
     sin duplicar, y quita solo los propios.
   - **statusLine**: como hoy; si hay una ajena, puede envolverla guardando la original
     para ejecutarla y restaurarla al desinstalar.
   - Respaldo antes de cada cambio.
2. `scripts/install.sh`: comprueba macOS 13 o superior y las herramientas de Apple
   (indica `xcode-select --install`); pide permiso para hooks, línea de estado y
   envoltura (o flags para aceptar/rechazar); `KeepAlive` solo ante fallos, para que
   "Salir" funcione; desinstalar revierte todo.
3. `README.md` (español: requisitos, instalar, desinstalar, qué lee y guarda, límites) y
   `.gitignore`.

Antes de empezar, este diseño se guarda en
`docs/superpowers/specs/2026-11-30-barra-de-menu-design.md`.

## Verificación

1. `scripts/build.sh test`, `scripts/hook-test.sh` (incluye la línea previa) y
   `scripts/settings-test.sh` (incluye hooks y envoltura sobre archivos temporales).
2. Chip Apple: compilar el núcleo y revisar tipos de toda la app con
   `-target arm64-apple-macosx13.0`, en el scratchpad.
3. Copia limpia del proyecto sin `build/`: compila y pasa las pruebas.
4. Arnés temporal en este Mac: abrir el panel por código y capturarlo con `screencapture`,
   en claro y oscuro; probar `touchBar: false`.
5. Instalar aquí: los hooks ya existentes no se duplican (comparar `settings.json`).
6. CPU con la barra de menú animando (app y `WindowServer`). Objetivo menor a 2 %; si no,
   4 cuadros por segundo.

**No se puede comprobar aquí:** un Mac sin Touch Bar, chip Apple, macOS más nuevo ni
pantallas con muesca. Conviene que alguien lo pruebe antes de difundirlo.

## Decisiones mías para revisar

- En este Mac se verán las dos (menú y Touch Bar); `menuBar: false` la quita.
- La interfaz sigue en español y la app conserva el nombre `TouchbarAddon`.
- La Touch Bar se detecta por el modelo del Mac.
- Una línea de estado ajena se envuelve solo si la persona acepta.
- El fijado 📌 no se recuerda al reiniciar.
- No creo repositorio ni publico nada: eso lo decides tú. Antes de publicar conviene
  revisar `docs/` por datos personales.
- Mínimo macOS 13: los Mac con versiones anteriores quedan fuera.

## Notas de implementación (2026-11-30)

- La barra de menú anima a 4 cuadros por segundo; la Touch Bar sigue a 8.
- CPU medida con una sesión trabajando: barra de menú sola ~1,6–1,9 % (quieta ~0 %); app
  instalada con menú y Touch Bar a la vez ~3,6–3,9 %, sobre el objetivo de 2 % en este Mac.
  En un Mac sin Touch Bar solo existe la parte del menú. `WindowServer` no se pudo aislar.
- Las filas del panel van: en espera primero y luego por proyecto.
- Sin Touch Bar la barra de menú se muestra aunque `menuBar` sea `false`.
- Verificado: instancia única, "Salir" no se reinicia, un fallo sí; compila y enlaza para
  arm64; copia limpia pasa las pruebas.
- Pruebas: se agrega `scripts/install-test.sh`.
