# Hooks de Kiro

Formato oficial verificado contra https://kiro.dev/docs/hooks/ (esquema `v1`): `version`, `hooks[]` con `name`, `trigger` (PascalCase), `matcher`, `action.type/command` y `timeout` al nivel del hook (no dentro de `action`). La prueba `Monitor.Tests.ps1` valida este esquema.

## Verificación de que se ejecutan

Comprobado el 2026-12-05 con Kiro CLI 3.5.0 en una sesión no interactiva (`kiro-cli --v3 chat --no-interactive --trust-workspace`) sobre un repositorio de prueba con un hook `PreToolUse` (matcher `shell`) y un hook `Stop`:

- `PreToolUse` con `matcher: "shell"` se dispara para la herramienta `execute_pwsh` y recibe el JSON por stdin (`tool_name`, `tool_input.command`).
- `Stop` con `exit 1` y mensaje en stderr hace que el agente continúe y atienda el mensaje.
- En la sesión del IDE, `git-guard` bloqueó comandos reales (`Remove-Item -Recurse -Force`, `git clean -fd`) antes de ejecutarlos.
- Sin `--v3` el modo no interactivo no ejecutó los hooks del workspace. Por eso el monitor usa `--v3 --trust-workspace`.

Los hooks se cargan al iniciar una sesión nueva. En CLI, `/hooks` muestra los cargados.

## quality-gate (Stop)

Archivo: `.kiro/hooks/quality-gate.json` (timeout 900 s). Comando: `scripts/automation/quality-gate.ps1`.

1. Calcula el alcance: cambios sin commit **y** commits propios no integrados (`origin/develop..HEAD` y `@{u}..HEAD`). Un working tree limpio no exime de validar commits pendientes. Solo termina sin hacer nada si no hay ni cambios ni commits pendientes.
2. Ejecuta `secret-scan.ps1`, que escanea cada commit pendiente por separado (un secreto añadido y retirado después sigue en el historial).
3. Si existe `pom.xml`: `mvn -B -ntp verify`. Si no existe, lo indica y sigue.
4. Si algo falla: escribe el motivo en stderr y sale con 1.

No ejecuta commit, push ni ninguna operación de Git que modifique el repositorio. No tiene variable de omisión.

## git-guard (PreToolUse)

Archivo: `.kiro/hooks/git-guard.json` (timeout 20 s, matcher `shell`, categoría oficial de herramientas de shell). Comando: `scripts/automation/git-guard.ps1`. Sale con 2 para bloquear y escribe el motivo en stderr.

**Es una medida auxiliar.** Las expresiones regulares sobre texto de comandos no son una frontera de seguridad: scripts, alias, variables o codificación pueden esquivarlas. Reduce errores accidentales del agente.

| Categoría | Bloqueado |
|---|---|
| Ramas protegidas (`main`, `master`, `develop`) | `commit`, `merge`, `rebase`, `cherry-pick`, `revert`, `am`, y `push` desde ellas o hacia ellas. |
| Force push | `--force`, `--force-with-lease`, `-f`, refspec `+x`, `--delete`, `--mirror`, `--prune`. |
| Destructivos | `reset --hard`, `clean -f`, `branch -D`, `stash drop/clear`, `checkout .`, `restore .`, `filter-branch`, `update-ref`, `reflog`, `rm -rf`, `Remove-Item -Recurse -Force`. |
| GitHub CLI | `gh pr merge`, `--admin`, `gh api` con método efectivo distinto de GET/HEAD (incluido el POST implícito por `-f`, `-F`, `--field`, `--raw-field` o `--input`), borrado de recursos, `gh auth token`. |
| Secretos | Tokens, claves privadas y `password="..."` en el comando; `git add` de `.env`, `*.pem`, `*.key`; `git add -f`. |
| Otros | `--no-verify`. |

Permitido: lectura (`status`, `diff`, `log`, `fetch`, `pull --ff-only`), crear ramas, `commit` y `push` normal en `feature/*`, `gh pr create/list/edit/comment`, `gh api` de solo lectura.

## Desactivar

Eliminar o renombrar el JSON correspondiente en `.kiro/hooks/` y reiniciar la sesión. En el servidor, la protección que no se puede desactivar desde el agente es la de GitHub (ramas protegidas y CI).
