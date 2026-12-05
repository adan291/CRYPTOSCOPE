# Hook Stop (fin de turno del agente): puerta de calidad.
# - Alcance: cambios sin commitear Y commits propios aun sin integrar (vs origin/develop o upstream).
#   Un working tree limpio NO exime de validar commits pendientes.
# - Solo sale sin hacer nada si no hay cambios ni commits pendientes.
# - Ejecuta escaneo de secretos (por commit) y, si hay pom.xml, `mvn verify`.
# - Si algo falla: exit 1 con el error en stderr. Nunca hace commit ni push.
# No existe ninguna variable de entorno para omitirlo: un control que el propio agente puede
# desactivar no es un control. La validacion obligatoria vive ademas en GitHub Actions.
param([switch]$NoMaven, [string]$Base = 'origin/develop')
$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'Common.ps1')
# Consumir stdin del hook sin depender de el
try { if ([Console]::IsInputRedirected) { [void][Console]::In.ReadToEnd() } } catch { }
$root = Get-RepoRoot
if (-not $root) { Write-Output 'quality-gate: no es un repositorio git.'; exit 0 }
Set-Location $root
$dirty = Test-HasChanges
$pending = @(Get-PendingCommitList -Base $Base)
if (-not $dirty -and $pending.Count -eq 0) { Write-Output 'quality-gate: sin cambios ni commits pendientes de integrar.'; exit 0 }
Write-Output "quality-gate: verificando (cambios sin commit: $dirty, commits pendientes: $($pending.Count))."
$failures = @()
& (Join-Path $PSScriptRoot 'secret-scan.ps1') -Base $Base | Out-Null
if ($LASTEXITCODE -ne 0) {
    $failures += 'secret-scan detecto posibles secretos en los cambios o en commits pendientes. Ejecuta scripts/automation/secret-scan.ps1 para ver el detalle y retiralos (un secreto retirado en un commit posterior sigue en el historial).'
}
if ((Test-Path (Join-Path $root 'pom.xml')) -and -not $NoMaven) {
    $mvn = Get-Command mvn -ErrorAction SilentlyContinue
    if (-not $mvn) {
        $failures += 'Hay pom.xml pero mvn no esta en el PATH.'
    } else {
        $out = & mvn -B -ntp verify 2>&1
        if ($LASTEXITCODE -ne 0) {
            $tail = ($out | Select-Object -Last 60) -join "`n"
            $failures += "mvn verify fallo (exit $LASTEXITCODE). Ultimas lineas:`n$tail"
        } else {
            Write-Output 'quality-gate: mvn verify OK.'
        }
    }
} else {
    Write-Output 'quality-gate: sin pom.xml, se omite mvn verify.'
}
if ($failures.Count -gt 0) {
    Write-Err 'quality-gate FALLO. Corrige lo siguiente antes de terminar (no hagas commit ni push):'
    foreach ($f in $failures) { Write-Err $f }
    exit 1
}
Write-Output 'quality-gate: OK.'
exit 0
