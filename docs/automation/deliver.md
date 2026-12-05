# /deliver

Publica la rama `feature/*` actual como PR hacia `develop`. En Kiro se invoca con `/deliver` (steering manual `.kiro/steering/deliver.md`). Otros agentes ejecutan el script directamente.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/automation/deliver.ps1 `
  -Title "feat: ..." -Summary "..." -Limitations "..." -CommitMessage "feat: ..." [-DryRun] [-Yes]
```

## Flujo

1. Rechaza `main`, `develop` y cualquier rama que no sea `feature/*`.
2. Comprueba `gh` instalado y autenticado; hace `fetch` de `origin/develop`.
3. Muestra `git status` y `git diff --stat`.
4. Falla si no hay cambios ni commits nuevos, o si hay cambios sin `-CommitMessage`.
5. Ejecuta `secret-scan.ps1`.
6. Ejecuta `mvn -B -ntp verify` si hay `pom.xml`; si no, lo registra como limitación.
7. Sin `-Yes` termina con código 3 (falta confirmación). `-DryRun` termina tras mostrar el plan.
8. Con `-Yes`: `git add -A` y commit si hay cambios, `git push -u origin <rama>` (nunca force).
9. Si hay una PR abierta de esa rama a `develop`, la actualiza con `gh pr edit`. Si no, crea una con `gh pr create --base develop`.

El cuerpo de la PR incluye resumen, pruebas ejecutadas, limitaciones y lista de commits. Nunca se hace merge.

## Códigos de salida

| Código | Significado |
|---|---|
| 0 | Correcto (o `-DryRun` completado). |
| 1 | Error o validación fallida. |
| 3 | Falta confirmación: repetir con `-Yes` tras la aprobación del usuario. |
