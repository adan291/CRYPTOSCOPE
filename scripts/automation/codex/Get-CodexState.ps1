# Consulta (solo lectura) el estado de la revision de Codex de la PR asociada a la rama actual.
# Salida: JSON. Con -PromptPath escribe ademas el prompt con los hallazgos NUEVOS (datos no confiables).
# No modifica GitHub ni el repositorio (el ledger solo se lee; no se marca nada como procesado aqui).
param(
    [string]$Branch,
    [string]$PromptPath
)
$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot '..\Common.ps1')
. (Join-Path $PSScriptRoot 'CodexLib.ps1')
$root = Get-RepoRoot
if (-not $root) { Write-Err 'get-codex-state: no es un repositorio git.'; exit 1 }
Set-Location $root
if (-not $Branch) { $Branch = Get-CurrentBranch }
$localHead = ([string](& git rev-parse HEAD)).Trim()
$headDate = ([string](& git log -1 --format=%cI HEAD)).Trim()
try {
    $pr = Get-PrForBranch -Branch $Branch
    if (-not $pr) { Write-Err "get-codex-state: no hay PR para la rama '$Branch'."; exit 1 }
    $ledger = Read-Ledger -Path (Get-LedgerPath -Root $root -Pr ([int]$pr.number)) -Pr ([int]$pr.number)
    $snap = Get-CodexSnapshot -Branch $Branch -LocalHead $localHead -HeadCommitDate $headDate -Ledger $ledger
} catch {
    Write-Err "get-codex-state: $($_.Exception.Message)"
    exit 1
}
$new = @(Get-NewFindings -Findings $snap.HeadFindings -Ledger $ledger)
if ($PromptPath -and $new.Count -gt 0) {
    $dir = Split-Path -Parent $PromptPath
    if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $txt = New-CodexPrompt -Findings $new -Sha $snap.HeadSha -Cycle ([int]$ledger.cycles + 1) -Branch $Branch
    [IO.File]::WriteAllText($PromptPath, $txt, (New-Object System.Text.UTF8Encoding($false)))
}
$summary = [pscustomobject]@{
    pr = $snap.Pr; url = $snap.Url; prState = $snap.PrState
    headSha = $snap.HeadSha; localHead = $snap.LocalHead; headSynced = $snap.HeadSynced
    classification = $snap.Classification
    reviewedSha = $(if ($snap.ReviewState) { $snap.ReviewState.CommitSha } else { $null })
    reviewStatus = $(if ($snap.ReviewState) { $snap.ReviewState.Status } else { $null })
    reviewMatchesHead = $snap.ReviewedShaMatches
    openFindingsForHead = @($snap.HeadFindings | Where-Object { -not $_.Resolved }).Count
    newFindings = @($new | ForEach-Object { [pscustomobject]@{ id = $_.Id; priority = $_.Priority; path = $_.Path; line = $_.Line; title = $_.Title } })
    staleOpenFindings = $snap.StaleOpenFindings
    checks = @($snap.Checks)
    ledgerCycles = [int]$ledger.cycles
    promptPath = $(if ($PromptPath -and $new.Count -gt 0) { $PromptPath } else { $null })
}
$summary | ConvertTo-Json -Depth 6
exit 0
