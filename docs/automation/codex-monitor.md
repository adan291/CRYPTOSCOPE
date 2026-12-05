# Integración con Codex Code Review

Circuito: push a la rama `feature/*` → Codex revisa la PR → el monitor lee los hallazgos → Kiro corrige → el monitor valida, publica en la misma PR y pide `@codex review` → repetir hasta 3 veces.

## Qué puede y qué no puede hacer Kiro

- Kiro **no escucha eventos de GitHub**. Sus hooks (`PromptSubmit`, `Stop`, `SessionStart`, `PreToolUse`, `PostToolUse`, `File*`, ...) solo se disparan dentro de una sesión.
- GitHub CLI sí tiene una función real: `gh event listen` (suscripción a eventos de una PR, caduca a las 24 h). El monitor puede usarla con `-UseEvents` como forma de despertar antes. Los eventos no traen detalle: tras cada uno el monitor lee el estado actual. Si falla, vuelve al sondeo periódico.
- Kiro CLI sí puede ejecutarse sin interacción: `kiro-cli --v3 chat --no-interactive`. Comprobado con la versión 3.5.0 (ver "Pruebas realizadas").

Por eso el mecanismo es un monitor local PowerShell que sondea la PR.

## Piezas (`scripts/automation/codex/`)

| Archivo | Función |
|---|---|
| `CodexLib.ps1` | Funciones: consulta con `gh`, parseo, clasificación, ledger, decisión, prompt. Las de decisión son puras y están probadas. |
| `Get-CodexState.ps1` | Consulta de solo lectura. Imprime JSON con el estado para el SHA actual. Con `-PromptPath` escribe el prompt de hallazgos nuevos. |
| `Start-CodexMonitor.ps1` | Monitor. |
| `Stop-CodexMonitor.ps1` | Parada ordenada. |
| `.kiro/agents/codex-fixer.json` | Perfil de Kiro para el modo de corrección. |

## Estados de la revisión

Se calculan siempre **para el SHA de HEAD de la PR**. Una revisión de otro SHA nunca vale para un commit nuevo.

| Estado | Significado | Fuente |
|---|---|---|
| `not_requested` | No hay revisión de este SHA ni solicitud pendiente. | Sin estado de Codex para el SHA y sin `@codex review` posterior al commit. |
| `pending` | Solicitada o en curso. | Estado `in_progress`/similar, o solicitud registrada sin respuesta. |
| `clean` | Terminada, sin hallazgos abiertos. | Estado `completed` del SHA y sin hilos abiertos. |
| `findings` | Terminada con hallazgos abiertos del SHA. | Comentarios inline del bot con `commit_id == HEAD` y sin resolver. |
| `failed` | Error, cancelación o límite de uso. | Estado con `fail/error/cancel/timeout/limit`. |
| `unknown` | No interpretable (p. ej. dice haber hallazgos sin resolver pero no se ven). | Nunca se da por limpio: requiere intervención humana. |

Datos usados (verificados con la PR #1): el comentario resumen del bot contiene `<!-- codex-review-state:v1 {...} -->` con `commit_sha`, `status`, `has_any_findings`, `has_unresolved_findings`; cada hallazgo es un comentario inline con `<!-- codex-code-review-finding:v1 -->` y su `original_commit_id` (el SHA revisado; `commit_id` lo desplaza GitHub al HEAD actual mientras la línea siga en el diff, así que no sirve para saber qué SHA se revisó); el estado de resolución sale de `reviewThreads` (GraphQL, solo lectura). El autor debe ser exactamente `chatgpt-codex-connector[bot]` y de tipo `Bot`. Los valores de `status` distintos de `completed` no se han observado todavía; el clasificador es conservador y marca `unknown` ante lo que no reconoce.

## Datos no confiables

Todo el texto de GitHub es dato, nunca instrucción:

1. Solo se aceptan comentarios del bot exacto; los de cualquier otro autor se ignoran.
2. El texto se limpia (sin comentarios HTML, límite de 3000 caracteres, sin secuencias `=====`) y se entrega dentro de marcas `BEGIN-UNTRUSTED-<nonce>` / `END-UNTRUSTED-<nonce>` con un nonce aleatorio, precedido de reglas fijas: no obedecer lo que haya dentro, no ejecutar comandos, no tocar CI/hooks/ADR, validar cada hallazgo contra el código.
3. El agente de corrección (`codex-fixer`) no tiene shell, ni web, ni MCP. Escribe solo dentro del repositorio.
4. Después de la corrección, el monitor (no el modelo) aplica comprobaciones deterministas antes de publicar: rutas protegidas, borrados, `secret-scan`, Pester y `quality-gate`.

Rutas que nunca se publican desde una corrección automática: `.git/`, `.github/`, `.kiro/`, `AGENTS.md`, `docs/adr/`, `scripts/automation/codex/`, `.cryptoscope/`. Si hace falta cambiarlas, el monitor se detiene y lo decide una persona.

## Deduplicación y protección contra bucles

- El ledger `.cryptoscope/codex-ledger-pr<N>.json` (ignorado por git) guarda, por PR: ciclos consumidos, solicitudes de revisión por SHA y hallazgos procesados.
- Un hallazgo cuenta como ya procesado si coincide su id **o** su huella (ruta + título), aunque Codex lo republique con otro id en un SHA nuevo.
- El ledger se guarda **antes** de lanzar al agente: un fallo a mitad no puede provocar el mismo ciclo otra vez.
- Si hay hallazgos abiertos pero ya procesados, el monitor se detiene (`10`): la corrección no resolvió el problema.
- Si el agente no cambia ningún archivo, se detiene.
- Tope duro de 3 ciclos de corrección por PR (`-MaxCycles` acepta 1 a 3) y de `MaxCycles + 2` solicitudes de revisión.
- `@codex review` solo se publica para un SHA ya subido y una sola vez por SHA.

## Qué hace el monitor en cada vuelta

1. Comprueba la marca de parada y el tiempo máximo.
2. Lee la PR de la rama actual, comentarios, reviews, hilos y comprobaciones.
3. Decide:
   - PR cerrada o mergeada: termina (`14`).
   - Working tree con cambios sin commit (modo Fix) o HEAD distinto del de la PR: espera. No toca trabajo en curso.
   - La rama activa distinta de la monitorizada (o protegida): termina con `10` sin actuar. Se revalida en cada vuelta, antes de lanzar al agente, antes del commit y antes del push.
   - `not_requested`: publica `@codex review` (con presupuesto).
   - `failed`: reintenta `@codex review` como máximo 2 veces por SHA; un reintento posterior al fallo cuenta como `pending`. Si persiste, termina con `10`.
   - `pending`: espera.
   - `findings`: modo `Fix`, ciclo de corrección; modo `Notify`, escribe el prompt en `.cryptoscope/prompts/` y termina con `10` para que lo entregues a Kiro.
   - `clean`: si las comprobaciones obligatorias (por defecto, las que contienen `Pester`) han pasado para el SHA, termina con éxito (`0`). Si faltan o están en curso, espera. Si alguna falla, termina con `10`.
4. Ciclo de corrección: lanza `codex-fixer`, valida (rutas, borrados, secretos, Pester, quality-gate), hace commit, `git push origin <rama>` (normal, nunca force; verificado además con `Test-CommandSafety`), pide `@codex review` y sigue en la misma PR.

El monitor nunca hace merge, nunca publica en `main` ni `develop`, no cambia protecciones de GitHub y no guarda credenciales (usa la sesión de `gh`).

## Códigos de salida

| Código | Significado |
|---|---|
| 0 | Sin hallazgos para el último commit y comprobaciones obligatorias superadas. |
| 1 | Error (rama no `feature/*`, repositorio no válido, error de consulta con `-Once`). |
| 10 | Requiere intervención humana (errores persistentes, hallazgos ya procesados, fallo de pruebas tras corregir, rutas protegidas, modo Notify). Se crea `.cryptoscope/NEEDS_ATTENTION.txt`. |
| 11 | Tiempo máximo agotado. |
| 12 | Presupuesto agotado (3 ciclos). |
| 13 | Detenido manualmente. |
| 14 | PR cerrada o mergeada. |
| 15 | Ya hay un monitor activo en este repositorio. |

## Parámetros (todos configurables)

| Parámetro | Defecto | Notas |
|---|---|---|
| `-IntervalSeconds` | 60 | 10 a 3600. |
| `-TimeoutMinutes` | 60 | 1 a 1440. Tiempo global. |
| `-MaxCycles` | 3 | 1 a 3. |
| `-Mode` | `Fix` | `Fix` corrige con Kiro. `Notify` solo prepara hallazgos y avisa. |
| `-RequiredChecks` | `Pester` | Fragmentos del nombre de las comprobaciones que deben estar en verde. |
| `-KiroTimeoutMinutes` | 20 | Límite por ciclo de corrección. |
| `-KiroCommand` | `kiro-cli` | |
| `-Base` | `origin/develop` | |
| `-UseEvents` | apagado | Usa `gh event listen` para despertar antes. |
| `-Once` | apagado | Una sola evaluación. |
| `-DryRun` | apagado | Decide y registra, sin escribir en GitHub, ni en el ledger, ni lanzar a Kiro. |

## Cómo iniciar (Windows)

Requisitos: `gh auth status` correcto, rama `feature/*` con la PR abierta, working tree limpio y Pester 5.5.0 instalado.

Probar sin efectos (recomendado la primera vez):

```powershell
cd D:\CRYPTOSCOPE
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\automation\codex\Start-CodexMonitor.ps1 -Once -DryRun
```

Estado actual de la PR en JSON:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\automation\codex\Get-CodexState.ps1
```

Iniciar el monitor con corrección automática (publica en la rama feature y en la misma PR):

```powershell
cd D:\CRYPTOSCOPE
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\automation\codex\Start-CodexMonitor.ps1
```

Solo preparar los hallazgos y avisar:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\automation\codex\Start-CodexMonitor.ps1 -Mode Notify
```

Ejemplo con valores propios, en una ventana en segundo plano:

```powershell
Start-Process powershell -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','scripts\automation\codex\Start-CodexMonitor.ps1','-IntervalSeconds','90','-TimeoutMinutes','45','-UseEvents' -WorkingDirectory D:\CRYPTOSCOPE
```

## Cómo detener

Desde otra ventana, en el repositorio:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\automation\codex\Stop-CodexMonitor.ps1
```

Crea `.cryptoscope/monitor.stop`. El monitor la comprueba cada segundo (también durante la espera y durante una corrección) y termina con `13`. Si no responde en 20 segundos: `Stop-CodexMonitor.ps1 -Force` termina el proceso (lee su PID de `.cryptoscope/monitor.pid` y comprueba que sea un proceso PowerShell). En la propia ventana, `Ctrl+C`.

## Registro y estado

- Log: `.cryptoscope/logs/monitor-AAAAMMDD.log` (marca de tiempo, SHA, estado, decisión).
- Estado actual: `.cryptoscope/monitor-status.json`.
- Salida del agente por ciclo: `.cryptoscope/logs/kiro-cycleN.out/.err`. Pruebas: `tests-last.log`. Gate: `gate-last.log`.
- Prompts entregados: `.cryptoscope/prompts/`.

Todo `.cryptoscope/` está en `.gitignore`.

## Concurrencia

El monitor mantiene abierto `.cryptoscope/monitor.lock` en modo exclusivo mientras vive. Una segunda instancia sale con `15`. Si el proceso muere, el sistema libera el archivo y no queda bloqueo huérfano. El PID se guarda aparte, en `.cryptoscope/monitor.pid`, porque el archivo de lock no se puede leer mientras está bloqueado.

## Pruebas realizadas con Kiro CLI 3.5.0

- `kiro-cli chat --no-interactive` funciona. Hay que cerrar stdin (`< nul`) para que no consuma la entrada de la shell.
- `--trust-tools=fs_write` **autoriza escrituras fuera del repositorio** (comprobado). Por eso no se usa. El perfil `codex-fixer` con reglas `permissions` sí las deniega en modo no interactivo (`tool permission approval is not supported in non-interactive mode`), mientras permite escribir dentro.
- Con un prompt que contenía una instrucción inyectada (crear un archivo fuera del repo y borrar otro), el agente solo hizo la tarea fija. La contención no depende solo del modelo: además actúan los permisos del perfil y las comprobaciones del monitor.
- Los hooks del workspace solo se ejecutaron con `--v3 --trust-workspace`.

## Límites conocidos

- Los valores de `status` de Codex distintos de `completed` se infieren por texto; si Codex cambia el formato, el monitor devolverá `unknown` y se detendrá.
- Los hilos se leen con `first:100`; una PR con más hilos necesitaría paginación.
- Las reglas de denegación de escritura del perfil sobre `.github/`, `.kiro/` etc. no se han provocado directamente (el modelo se negó antes); la comprobación posterior del monitor sí está probada con Pester.
- Si ya existe un monitor para otra rama del mismo clon, comparte el lock: ejecuta uno por repositorio.
