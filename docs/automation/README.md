# Automatización de desarrollo de CRYPTOSCOPE

Automatización local basada en scripts PowerShell (5.1) que cualquier agente (Kiro, GPT/Codex u otro) o persona puede ejecutar. Kiro los conecta mediante hooks; los demás agentes siguen `AGENTS.md`.

## Componentes

| Pieza | Ubicación | Función |
|---|---|---|
| Hook de calidad | `.kiro/hooks/quality-gate.json` (trigger `Stop`) | Al terminar el agente, si hay cambios: `secret-scan` y `mvn verify` (si existe `pom.xml`). Si falla, devuelve el error al agente. No hace commit ni push. |
| Hook de protección | `.kiro/hooks/git-guard.json` (trigger `PreToolUse`) | Bloquea comandos peligrosos antes de ejecutarlos. |
| Procedimiento `/deliver` | `.kiro/steering/deliver.md` + `scripts/automation/deliver.ps1` | Commit, push y PR hacia `develop`. |
| Reglas para agentes | `AGENTS.md` | Mismas reglas para agentes que no usan hooks de Kiro. |
| Scripts | `scripts/automation/` | `Common.ps1`, `git-guard.ps1`, `quality-gate.ps1`, `secret-scan.ps1`, `deliver.ps1`, `run-tests.ps1`. |
| Pruebas | `scripts/automation/tests/` | Pester, 60 casos. |

## Requisitos

- Windows PowerShell 5.1, Git, Maven y JDK (cuando exista `pom.xml`).
- GitHub CLI (`winget install GitHub.cli`) y `gh auth login`. La credencial queda en el llavero del sistema, nunca en el repositorio.
- Los hooks se cargan al iniciar una sesión nueva de Kiro.

## Pruebas

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/automation/run-tests.ps1
```

## Variables de entorno

| Variable | Efecto |
|---|---|
| `CRYPTOSCOPE_SKIP_GATE=1` | El hook de calidad no hace nada (uso puntual). |

## Límites

- Los hooks son protección local. No sustituyen las branch protection rules de GitHub.
- `git-guard` analiza el texto del comando. Un comando ofuscado puede esquivarlo.
- Configuración recomendada en GitHub (manual): proteger `main` y `develop` exigiendo PR, sin force push ni borrado, y sin permitir bypass a administradores.
- Con Maven aún inexistente, el hook de calidad solo ejecuta el escaneo de secretos.

Detalle: [hooks.md](hooks.md) y [deliver.md](deliver.md).
