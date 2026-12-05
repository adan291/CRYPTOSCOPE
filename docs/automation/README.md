# Automatización de desarrollo de CRYPTOSCOPE

Automatización local basada en scripts PowerShell (5.1) que cualquier agente (Kiro, GPT/Codex u otro) o persona puede ejecutar. Kiro los conecta mediante hooks; los demás agentes siguen `AGENTS.md`. GitHub Actions repite las comprobaciones de forma independiente.

## Componentes

| Pieza | Ubicación | Función |
|---|---|---|
| Hook de calidad | `.kiro/hooks/quality-gate.json` (trigger `Stop`) | Al terminar el agente, si hay cambios **o commits pendientes de integrar**: `secret-scan` por commit y `mvn verify` (si existe `pom.xml`). Si falla, devuelve el error al agente. No hace commit ni push. |
| Hook de protección | `.kiro/hooks/git-guard.json` (trigger `PreToolUse`, matcher `shell`) | Medida auxiliar: bloquea patrones peligrosos conocidos. No es una frontera de seguridad. |
| Procedimiento `/deliver` | `.kiro/steering/deliver.md` + `scripts/automation/deliver.ps1` | Commit, push y PR hacia `develop`. |
| CI independiente | `.github/workflows/automation-ci.yml` | Pester 5.5.0 en Windows y `mvn verify` si existe `pom.xml`, en cada PR hacia `main` y `develop`. |
| Integración con Codex | `scripts/automation/codex/` | Consulta de estado, deduplicación, monitor y parada. Ver [codex-monitor.md](codex-monitor.md). |
| Perfil de agente | `.kiro/agents/codex-fixer.json` | Perfil de Kiro sin shell, con escritura limitada al repositorio, usado por el monitor. |
| Reglas para agentes | `AGENTS.md` | Mismas reglas para agentes que no usan hooks de Kiro. |
| Pruebas | `scripts/automation/tests/` | Pester 5.5.0. |

## Requisitos

- Windows PowerShell 5.1, Git, Maven y JDK 21 (cuando exista `pom.xml`).
- GitHub CLI (`winget install GitHub.cli`) y `gh auth login`. La credencial queda en el llavero del sistema, nunca en el repositorio.
- Kiro CLI 3.x (probado con 3.5.0) para el modo de corrección automática.
- Pester 5.5.0, sin permisos de administrador:

```powershell
Install-Module Pester -RequiredVersion 5.5.0 -Scope CurrentUser -Force -SkipPublisherCheck
```

La misma versión se instala en GitHub Actions. Pester 3.4.0 (la que trae Windows) puede coexistir: `run-tests.ps1` carga siempre la 5.5.0.

## Pruebas

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/automation/run-tests.ps1
# con informe NUnit:
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/automation/run-tests.ps1 -ResultPath .cryptoscope/results/pester.xml
```

Falla si falta Pester 5.5.0, si alguna prueba falla o si no se ejecuta ninguna.

## Qué es un control y qué no

- Controles reales: protección de ramas en GitHub (configuración manual, no la toca ninguna automatización), CI obligatorio y revisión humana del PR.
- Ayudas locales: los hooks y `git-guard`. Analizan texto; un comando ofuscado, un script o un alias pueden esquivarlos. No se debe confiar en ellos como barrera.
- No existe ninguna variable de entorno para omitir el quality-gate. (`CRYPTOSCOPE_SKIP_GATE` se eliminó: un control que el propio agente puede desactivar no es un control.)
- Configuración recomendada en GitHub (manual): proteger `main` y `develop` exigiendo PR y la comprobación `Automation CI / Pester (Windows)`, sin force push ni borrado y sin bypass para administradores.

Detalle: [hooks.md](hooks.md), [deliver.md](deliver.md), [codex-monitor.md](codex-monitor.md).
