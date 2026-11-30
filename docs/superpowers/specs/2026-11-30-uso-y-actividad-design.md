# Uso de tokens y actividad de Claude en la Touch Bar (diseño corto)

Fecha: 2026-11-30. Estado: reemplazado por `2026-11-30-claude-animado-design.md`.

## Intención

Ver en la Touch Bar cuánto se ha gastado, cuánto queda y qué está haciendo Claude. La versión actual solo muestra un color y permite saltar entre ventanas, y eso no alcanza.

## Decidido por el usuario

- Pide: uso de tokens, tokens disponibles y estado actual de Claude.
- Opción 1: **un número en el botón de la Control Strip y el resto al tocarlo**.

## Propuestas (corregibles)

**Botón:** `● 34%`. El color resume las sesiones, como hoy. El número es el **porcentaje usado del límite de 5 horas**: es de toda la cuenta, así que no salta entre sesiones. Sin ese dato se muestra el contexto de la sesión más urgente. Sin ninguno, queda como hoy. `"trayMetric": "context"` en `config.json` cambia la preferencia.

**Barra al tocar** (una sesión a la vez):

```
[✕] [● touchbar-addon 1/2 ›] [Bash: swift build] ctx 124k · 76k libres (62%)  5h 34% ↻14:20  sem 12%  [🗑]
```

- Empieza en la sesión más urgente. Tocar el nombre pasa a la siguiente.
- Tocar la actividad abre la ventana de esa sesión.
- Actividad: `Pensando`, `Bash: <comando>`, `Edit: <archivo>`, `Te pide permiso: …`, `Listo`, `Inactiva`.
- Lo que no haya llegado se muestra como `—`.
- 🗑 limpia las sesiones terminadas, como hoy.

**La barra deja de abrirse sola.** Mientras está abierta no hay tecla Esc, y un permiso es justo cuando puede hacer falta. `autoExpandOnAttention` pasa a `false` por defecto y se puede reactivar.

## Enfoques considerados

| Enfoque | A favor | En contra | |
|---|---|---|---|
| **Línea de estado** de Claude Code | Oficial. Da contexto y límites sin tocar credenciales ni red | Documentada solo para la terminal. Se actualiza con cada respuesta | **Elegido** |
| Leer el historial de la sesión (`transcript_path`) | Funcionaría en cualquier interfaz | No da los límites ni el tamaño del contexto. No comprobé que su formato esté documentado | Descartado por ahora |
| Consultar la API de uso con las credenciales | Límites sin depender de una sesión | Manipula credenciales y usa red | Descartado |

## Cómo se construye

- Subcomando `TouchbarAddon statusline`: lee el JSON de stdin y guarda el contexto en `~/.touchbar-addon/usage/<session_id>.json` y los límites en `limits.json`. Archivos aparte de `sessions/` para que no choquen con los hooks.
- En la terminal imprime una línea corta (`ctx 62% · 5h 34% · sem 12%`).
- Los hooks guardan además un resumen de la actividad a partir de `tool_input`, recortado a 40 caracteres.
- Se agrega `statusLine` a `~/.claude/settings.json`, con respaldo previo. Hoy no hay ninguna configurada.

## Objetivos, no objetivos y lo que sería un fracaso

- Objetivos: los tres datos pedidos, legibles de un vistazo.
- No objetivos: costo en dólares, historial, gráficos, sesiones de otras máquinas.
- Fracaso: que Claude Code se vuelva lento o muestre errores, que se muestren cifras vencidas como actuales, o que se pierda Esc sin haber tocado nada.

## Restricciones

- macOS 13.7.8, Swift 5.8.1, compilación con `scripts/build.sh` (sin SwiftPM ni XCTest).
- Los límites solo llegan a cuentas Pro, Max o Ultra, y después de la primera respuesta. Solo como porcentaje.
- El contexto puede venir vacío al empezar o después de `/compact`.
- Un comando puede contener secretos: se guarda recortado, en una carpeta con permisos 700.

## Por comprobar al construir

- Si la línea de estado corre en la extensión de VS Code y en la app de escritorio. Si no, esas sesiones muestran `—`.
- Formato real de `resets_at`. Una ventana ya vencida no se muestra.
- Que la fila quepa completa en el ancho de la Touch Bar. Si no, se acorta primero la actividad.

## Queda a criterio de quien construya

Textos exactos, anchos, colores, y estructura interna del código y las pruebas.
