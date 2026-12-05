# Hooks de Kiro

## quality-gate (Stop)

Archivo: `.kiro/hooks/quality-gate.json`. Comando: `scripts/automation/quality-gate.ps1`.

1. Sin cambios en `git status`: termina con 0.
2. Con cambios: ejecuta `secret-scan.ps1`.
3. Si existe `pom.xml`: ejecuta `mvn -B -ntp verify`. Si no existe, lo indica y sigue.
4. Si algo falla: escribe el motivo (y las últimas 60 líneas de Maven) en stderr y sale con 1. Kiro mantiene al agente trabajando con ese mensaje, una sola vez por turno.

No ejecuta commit, push ni ninguna operación de Git que modifique el repositorio.

## git-guard (PreToolUse)

Archivo: `.kiro/hooks/git-guard.json`. Comando: `scripts/automation/git-guard.ps1`. Sale con 2 para bloquear y escribe el motivo en stderr.

| Categoría | Bloqueado |
|---|---|
| Ramas protegidas (`main`, `master`, `develop`) | `commit`, `merge`, `rebase`, `cherry-pick`, `revert`, `am`, y `push` desde ellas o hacia ellas (`origin main`, `HEAD:main`). |
| Force push | `--force`, `--force-with-lease`, `-f`, refspec `+x`, `--delete`, `--mirror`, `--prune`. |
| Destructivos | `reset --hard`, `clean -f`, `branch -D`, `stash drop/clear`, `checkout .`, `restore .`, `filter-branch`, `update-ref`, `reflog`, `rm -rf`, `Remove-Item -Recurse -Force`. |
| GitHub CLI | `gh pr merge`, `--admin`, `gh api` con DELETE/PUT/PATCH/POST, borrado de repos/releases, `gh auth token`. |
| Secretos | Tokens (GitHub, AWS, Slack, Google, estilo OpenAI), claves privadas y `password="..."` en el comando; `git add` de `.env`, `*.pem`, `*.key`; `git add -f`. |
| Otros | `--no-verify`. |

Permitido: lectura (`status`, `diff`, `log`, `fetch`, `pull --ff-only`), crear ramas, `commit` y `push` normal en `feature/*`, `gh pr create/list/edit`.

## Desactivar

Eliminar o renombrar el JSON correspondiente en `.kiro/hooks/` y reiniciar la sesión.
