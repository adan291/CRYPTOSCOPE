---
inclusion: manual
---

# /deliver

Procedimiento para publicar el trabajo actual como Pull Request hacia `develop`. Usa siempre `scripts/automation/deliver.ps1`; no encadenes `git push` ni `gh pr` a mano.

1. Confirma la rama con `git branch --show-current`. Debe ser `feature/*`. Si es `main`, `develop` u otra, detente e indica al usuario que cree `feature/<nombre>`.
2. Prepara el titulo (estilo Conventional Commits), un resumen de 2 a 5 lineas y las limitaciones reales (cosas no probadas, pendientes).
3. Ejecuta el plan sin publicar:
   `powershell -NoProfile -ExecutionPolicy Bypass -File scripts/automation/deliver.ps1 -Title "<titulo>" -Summary "<resumen>" -Limitations "<limitaciones>" -CommitMessage "<mensaje>" -DryRun`
   Esto valida rama, secretos y pruebas (`mvn verify` si hay `pom.xml`) y muestra el estado de Git.
4. Muestra al usuario el plan (cambios, pruebas, PR nueva o actualizacion) y pide confirmacion, salvo que haya autorizado la publicacion de forma explicita en este mismo encargo.
5. Con autorizacion, repite el comando sin `-DryRun` y con `-Yes`. El script hace commit (si hay cambios), `git push -u origin <rama>` y crea la PR hacia `develop` o actualiza la existente.
6. Entrega la URL de la PR. No hagas merge, no uses `--admin`, no hagas force push. El merge lo hace el usuario.

Codigos de salida de `deliver.ps1`: 0 correcto, 1 error o validacion fallida, 3 falta confirmacion (`-Yes`).
