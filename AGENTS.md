# Reglas para agentes (Kiro, GPT/Codex y otros)

Estas reglas aplican a cualquier agente que trabaje en este repositorio.

- Ramas: `main` (estable) y `develop` (integracion). Nunca commit, push ni merge directos en ellas. Trabaja en `feature/<nombre>`.
- Publicar: usa `scripts/automation/deliver.ps1` (ver `docs/automation/deliver.md`). Abre PR hacia `develop`. Nunca hagas merge.
- Prohibido: force push, `--admin`, `--no-verify`, `git reset --hard`, `git clean -f`, borrados recursivos, `gh api` mutante.
- Secretos: no escribas tokens ni claves en archivos, logs ni comandos. `gh` guarda su credencial en el llavero del sistema.
- Antes de terminar, si hay `pom.xml`, `mvn -B -ntp verify` debe pasar. Los scripts de `scripts/automation/` son la fuente de verdad y no dependen de ningun agente concreto.
- Pide confirmacion al usuario antes de publicar (push o PR), salvo autorizacion explicita previa.
- Las especificaciones en `.kiro/specs/` y los ADR en `docs/adr/` no se modifican sin que el usuario lo pida.
