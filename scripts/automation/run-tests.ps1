# Ejecuta las pruebas de la automatizacion. Requiere Pester (3.x o superior).
$tests = Join-Path $PSScriptRoot 'tests'
Import-Module Pester -ErrorAction Stop
$r = Invoke-Pester -Path $tests -PassThru
if ($r.FailedCount -gt 0) { exit 1 }
exit 0
