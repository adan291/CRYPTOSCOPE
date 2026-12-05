# Detiene el monitor de Codex de este repositorio de forma ordenada (crea .cryptoscope/monitor.stop).
# El monitor comprueba la marca cada segundo, incluso durante una correccion en curso, y termina con codigo 13.
param([switch]$Force)  # -Force: ademas termina el proceso si no responde en 20 s
$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot '..\Common.ps1')
$root = Get-RepoRoot
if (-not $root) { Write-Err 'stop-monitor: no es un repositorio git.'; exit 1 }
$dir = Join-Path $root '.cryptoscope'
if (-not (Test-Path $dir)) { Write-Output 'No hay monitor activo (no existe .cryptoscope).'; exit 0 }
$lock = Join-Path $dir 'monitor.lock'
$active = $false
if (Test-Path $lock) {
    try { $s = New-Object System.IO.FileStream($lock, 'Open', 'ReadWrite', 'None'); $s.Dispose() } catch { $active = $true }
}
if (-not $active) { Write-Output 'No hay monitor activo.'; exit 0 }
Set-Content -Path (Join-Path $dir 'monitor.stop') -Value (Get-Date).ToString('o')
Write-Output 'Marca de parada creada. Esperando a que el monitor termine...'
for ($i = 0; $i -lt 20; $i++) {
    Start-Sleep -Seconds 1
    $still = $false
    try { $s = New-Object System.IO.FileStream($lock, 'Open', 'ReadWrite', 'None'); $s.Dispose() } catch { $still = $true }
    if (-not $still) { Write-Output 'Monitor detenido.'; exit 0 }
}
if ($Force) {
    $pf = Join-Path $dir 'monitor.pid'
    $txt = if (Test-Path $pf) { (Get-Content $pf -Raw).Trim() } else { '' }
    if ($txt -match '^\d+$') {
        $proc = Get-Process -Id ([int]$txt) -ErrorAction SilentlyContinue
        if ($proc -and $proc.ProcessName -match '^(powershell|pwsh)$') { & taskkill /PID $txt /T /F | Out-Null; Write-Output "Proceso $txt terminado a la fuerza."; exit 0 }
        Write-Err "stop-monitor: el PID $txt no corresponde a un proceso PowerShell; no se termina."; exit 1
    }
    Write-Err 'stop-monitor: no se encontro monitor.pid.'; exit 1
}
Write-Output 'El monitor sigue activo (puede estar terminando una correccion). Reintenta o usa -Force.'
exit 2
