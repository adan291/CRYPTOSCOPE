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
# Archivos nuevos sin seguir: se leen en streaming (sin limite de 1 MiB). Si no se pueden comprobar, falla cerrado.
$maxBytes = 200MB
foreach ($f in @(& git ls-files --others --exclude-standard 2>$null)) {
    if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { continue }
    $len = (Get-Item -LiteralPath $f).Length
    if ($len -gt $maxBytes) { $problems += "Archivo nuevo demasiado grande para escanear ($f): no se publica sin revisarlo."; continue }
    $reader = $null
    try {
        $reader = New-Object System.IO.StreamReader((Resolve-Path -LiteralPath $f).Path)
        $hit = $null
        while (($line = $reader.ReadLine()) -ne $null) {
            $n = Find-SecretInText $line
            if ($n) { $hit = $n; break }
        }
        if ($hit) { $problems += "Posible secreto en archivo nuevo ${f}: $hit" }
    } catch {
        $problems += "No se pudo leer el archivo nuevo $f para escanearlo: no se publica."
    } finally { if ($reader) { $reader.Dispose() } }
}$problems = @($problems | Select-Object -Unique)
if ($problems.Count -gt 0) {
    Write-Err 'secret-scan: se encontraron posibles secretos. No se publicara nada.'
    foreach ($p in $problems) { Write-Err "  - $p" }
    exit 1
}
Write-Output 'secret-scan: limpio.'
exit 0
