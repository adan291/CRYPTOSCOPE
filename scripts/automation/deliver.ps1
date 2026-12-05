# /deliver: publica la rama feature/* actual como Pull Request hacia develop.
# Nunca hace merge, force push ni toca main/develop.
#
# Codigos de salida: 0 ok, 1 error/validacion, 3 requiere confirmacion (reejecutar con -Yes).
param(
    [string]$Title,
    [string]$Summary,
    [string]$Limitations = 'Ninguna conocida.',
    [string]$CommitMessage,
    [switch]$Yes,      # autorizacion explicita del usuario para publicar (push + PR)
    [switch]$DryRun    # muestra el plan sin commit/push/PR
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'Common.ps1')

function Fail([string]$m) { Write-Err "deliver: $m"; exit 1 }

$root = Get-RepoRoot
if (-not $root) { Fail 'no es un repositorio git.' }
Set-Location $root

# 1. Rama
$branch = Get-CurrentBranch
if (Test-ProtectedBranch $branch) { Fail "estas en '$branch'. /deliver solo funciona desde feature/*." }
if (-not (Test-FeatureBranch $branch)) { Fail "la rama '$branch' no cumple feature/*." }

# 2. gh
$gh = Find-Gh
if (-not $gh) { Fail 'GitHub CLI (gh) no esta instalado.' }
& $gh auth status *> $null
if ($LASTEXITCODE -ne 0) { Fail 'gh no esta autenticado. Ejecuta: gh auth login' }

& git fetch origin $script:BaseBranch --quiet
if ($LASTEXITCODE -ne 0) { Fail "no se pudo hacer fetch de origin/$($script:BaseBranch)." }
$base = "origin/$($script:BaseBranch)"

# 3. Estado
Write-Output "== Rama: $branch (base: $base)"
Write-Output '== git status'
& git status --short
Write-Output '== git diff --stat (vs base + working tree)'
& git diff --stat $base

$hasChanges = Test-HasChanges
$ahead = [int](& git rev-list --count "$base..HEAD")
if (-not $hasChanges -and $ahead -eq 0) { Fail "no hay nada que entregar: sin cambios y sin commits respecto a $base." }
if ($hasChanges -and -not $CommitMessage) { Fail 'hay cambios sin commit: pasa -CommitMessage "tipo: descripcion".' }

# 4. Secretos
& (Join-Path $PSScriptRoot 'secret-scan.ps1')
if ($LASTEXITCODE -ne 0) { Fail 'secret-scan fallo. Retira los secretos antes de publicar.' }

# 5. Pruebas
$testResult = ''
if (Test-Path (Join-Path $root 'pom.xml')) {
    if (-not (Get-Command mvn -ErrorAction SilentlyContinue)) { Fail 'hay pom.xml pero mvn no esta en el PATH.' }
    Write-Output '== mvn -B -ntp verify'
    & mvn -B -ntp verify
    if ($LASTEXITCODE -ne 0) { Fail 'mvn verify fallo. No se publica.' }
    $testResult = 'mvn -B -ntp verify: OK'
} else {
    $testResult = 'No hay proyecto Maven (pom.xml) todavia: no se ejecutaron pruebas automaticas.'
    Write-Output "== $testResult"
}

# 6. Confirmacion
$existing = $null
$prJson = & $gh pr list --head $branch --base $script:BaseBranch --state open --json number,url 2>$null
if ($LASTEXITCODE -eq 0 -and $prJson) {
    $list = @($prJson | ConvertFrom-Json)
    if ($list.Count -gt 0) { $existing = $list[0] }
}
$accion = 'crear una PR nueva'
if ($existing) { $accion = "actualizar la PR #$($existing.number)" }
Write-Output "== Plan: commit=$hasChanges, push origin/$branch, $accion hacia $($script:BaseBranch). Sin merge."

if ($DryRun) { Write-Output 'deliver: -DryRun, no se publica nada.'; exit 0 }
if (-not $Yes) {
    Write-Output 'deliver: falta confirmacion del usuario. Reejecuta con -Yes tras su aprobacion.'
    exit 3
}

# 7. Commit
if ($hasChanges) {
    & git add -A
    & git commit -m $CommitMessage
    if ($LASTEXITCODE -ne 0) { Fail 'git commit fallo.' }
}

# 8. Push (nunca force)
& git push -u origin $branch
if ($LASTEXITCODE -ne 0) { Fail 'git push fallo (no se usa force).' }

# 9. PR
if (-not $Title) { $Title = (& git log -1 --pretty=%s).Trim() }
if (-not $Summary) { $Summary = (& git log "$base..HEAD" --pretty='- %s') -join "`n" }
$commits = (& git log "$base..HEAD" --pretty='- %h %s') -join "`n"
$body = @"
## Resumen
$Summary

## Pruebas ejecutadas
- $testResult
- secret-scan: limpio

## Limitaciones
$Limitations

## Commits
$commits

_Creada con /deliver. El merge debe hacerlo una persona._
"@
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("cryptoscope-pr-{0}.md" -f ([guid]::NewGuid().ToString('N')))
try {
    [IO.File]::WriteAllText($tmp, $body, (New-Object System.Text.UTF8Encoding($false)))
    if ($existing) {
        & $gh pr edit $existing.number --title $Title --body-file $tmp
        if ($LASTEXITCODE -ne 0) { Fail 'gh pr edit fallo.' }
        Write-Output "PR actualizada: $($existing.url)"
    } else {
        & $gh pr create --base $script:BaseBranch --head $branch --title $Title --body-file $tmp
        if ($LASTEXITCODE -ne 0) { Fail 'gh pr create fallo.' }
    }
} finally {
    if (Test-Path $tmp) { Remove-Item $tmp -Force }
}
exit 0
