# Ejecuta las pruebas de la automatizacion con Pester 5.5.0 (version fijada, misma que en CI).
# Instalacion sin administrador:
#   Install-Module Pester -RequiredVersion 5.5.0 -Scope CurrentUser -Force -SkipPublisherCheck
# Exit 0 = todas pasan y se ejecuto al menos una prueba. Cualquier otra cosa = fallo.
param([string]$ResultPath)
$ErrorActionPreference = 'Stop'
$required = '5.5.0'
$mod = Get-Module -ListAvailable Pester | Where-Object { $_.Version -eq [version]$required } | Select-Object -First 1
if (-not $mod) {
    [Console]::Error.WriteLine("run-tests: falta Pester $required. Instala: Install-Module Pester -RequiredVersion $required -Scope CurrentUser -Force -SkipPublisherCheck")
    exit 1
}
Import-Module Pester -RequiredVersion $required
$cfg = New-PesterConfiguration
$cfg.Run.Path = (Join-Path $PSScriptRoot 'tests')
$cfg.Run.PassThru = $true
$cfg.Output.Verbosity = 'Normal'
if ($ResultPath) {
    $dir = Split-Path -Parent $ResultPath
    if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $cfg.TestResult.Enabled = $true
    $cfg.TestResult.OutputFormat = 'NUnitXml'
    $cfg.TestResult.OutputPath = $ResultPath
}
$r = Invoke-Pester -Configuration $cfg
if ($r.TotalCount -lt 1) { [Console]::Error.WriteLine('run-tests: no se ejecuto ninguna prueba.'); exit 1 }
if ($r.FailedCount -gt 0 -or $r.FailedContainersCount -gt 0 -or $r.Result -ne 'Passed') { [Console]::Error.WriteLine("run-tests: fallos=$($r.FailedCount)"); exit 1 }
Write-Output "run-tests: OK ($($r.PassedCount) pruebas, Pester $required)."
exit 0
