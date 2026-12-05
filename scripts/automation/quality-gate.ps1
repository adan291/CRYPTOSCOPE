# Hook Stop (fin de turno del agente): puerta de calidad.
# - Sin cambios en el repositorio: no hace nada.
# - Con cambios: escaneo de secretos y, si hay pom.xml, `mvn verify`.
# - Si algo falla: exit 1 con el error en stderr (Kiro lo devuelve al agente).
# Nunca hace commit ni push. Saltar con CRYPTOSCOPE_SKIP_GATE=1.
param([switch]$NoMaven)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'Common.ps1')

# Consumir stdin del hook sin depender de el
try { if ([Console]::IsInputRedirected) { [void][Console]::In.ReadToEnd() } } catch { }

if ($env:CRYPTOSCOPE_SKIP_GATE -eq '1') { Write-Output 'quality-gate: omitido (CRYPTOSCOPE_SKIP_GATE=1).'; exit 0 }

$root = Get-RepoRoot
if (-not $root) { Write-Output 'quality-gate: no es un repositorio git.'; exit 0 }
Set-Location $root

if (-not (Test-HasChanges)) { Write-Output 'quality-gate: sin cambios, nada que verificar.'; exit 0 }

$failures = @()

& (Join-Path $PSScriptRoot 'secret-scan.ps1') | Out-Null
if ($LASTEXITCODE -ne 0) {
    $failures += 'secret-scan detecto posibles secretos en los cambios. Ejecuta scripts/automation/secret-scan.ps1 para ver el detalle y retiralos.'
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
