# Flujo de entrega con revisión de Codex — Tareas

Leyenda: `[ ]` pendiente, `[x]` hecha.

- [x] **W1** Redactar requisitos, diseño y tareas de este flujo y enlazarlo desde `.kiro/specs/cryptoscope/tasks.md`. Req: WF-001 a WF-014. Verif.: esta PR revisada por Codex con el monitor en `0` y mergeada.
- [ ] **W2** Documentar en `docs/automation/branch-protection.md` el comando `gh api` para proteger `main` y `develop` (lo ejecuta el usuario). Req: WF-015. Verif.: `gh api repos/adan291/CRYPTOSCOPE/branches/develop/protection` (lectura) muestra PR obligatoria, check `Pester (Windows)`, sin force push y `enforce_admins`.
- [ ] **W3** Tras el merge de T1, añadir `Maven verify` a las comprobaciones obligatorias del monitor y de la protección de ramas. Req: WF-012. Verif.: el monitor no sale con `0` si `Maven verify` falla en la PR.

## Plantilla por tarea del producto

Cada `Tn` de `.kiro/specs/cryptoscope/tasks.md` se completa con estos pasos (ver `design.md`):

1. Dependencias de `Tn` en `MERGED`.
2. Rama `feature/tNN-<slug>` desde `origin/develop`.
3. Implementación y verificación de la tarea.
4. `mvn -B -ntp verify` y Pester en verde.
5. `[x]` en `tasks.md`.
6. `deliver.ps1 -DryRun`, confirmación del usuario, `deliver.ps1 -Yes`.
7. Monitor `-Mode Notify` hasta código `0`, tratando hallazgos (máximo 3 ciclos).
8. Merge del usuario.
