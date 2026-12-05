# Escanea cambios (working tree, staged y CADA commit sin integrar por separado) en busca de secretos.
# Exit 0 = limpio, 1 = hallazgos. No imprime nunca el valor del secreto.
param(
    [string]$Base = 'origin/develop'
)

. (Join-Path $PSScriptRoot 'Common.ps1')

$problems = @()

# Archivos sensibles (modificados, nuevos o staged)
$files = @()
$files += @(& git diff --name-only 2>$null)
$files += @(& git diff --cached --name-only 2>$null)
$files += @(& git ls-files --others --exclude-standard 2>$null)
foreach ($f in ($files | Where-Object { $_ } | Select-Object -Unique)) {
    if (Test-SecretFileName $f) { $problems += "Archivo sensible: $f" }
}

# Contenido anadido
$diffs = @()
$diffs += , @(& git diff 2>$null)
$diffs += , @(& git diff --cached 2>$null)
foreach ($d in $diffs) {
    foreach ($n in (Find-DiffSecrets $d)) { $problems += "Posible secreto en diff: $n" }
}
# Cada commit pendiente por separado: un secreto anadido y retirado despues sigue en el historial.
foreach ($sha in (Get-PendingCommitList -Base $Base)) { $problems += @(Find-CommitSecrets -Sha $sha) }
# Archivos nuevos sin seguir
foreach ($f in @(& git ls-files --others --exclude-standard 2>$null)) {
    if ((Test-Path $f -PathType Leaf) -and ((Get-Item $f).Length -lt 1MB)) {
        $n = Find-SecretInText ((Get-Content $f -Raw -ErrorAction SilentlyContinue))
        if ($n) { $problems += "Posible secreto en archivo nuevo ${f}: $n" }
    }
}

$problems = @($problems | Select-Object -Unique)
if ($problems.Count -gt 0) {
    Write-Err 'secret-scan: se encontraron posibles secretos. No se publicara nada.'
    foreach ($p in $problems) { Write-Err "  - $p" }
    exit 1
}
Write-Output 'secret-scan: limpio.'
exit 0
