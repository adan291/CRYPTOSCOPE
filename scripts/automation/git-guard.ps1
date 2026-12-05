# Hook PreToolUse: bloquea comandos de shell peligrosos (exit 2 + motivo en stderr).
# Entrada: JSON del hook por stdin (tool_input.command) o parametro -Command.
param([string]$Command)

. (Join-Path $PSScriptRoot 'Common.ps1')

if (-not $Command) {
    $raw = ''
    try { if ([Console]::IsInputRedirected) { $raw = [Console]::In.ReadToEnd() } } catch { $raw = '' }
    if ($raw) {
        try {
            $j = $raw | ConvertFrom-Json
            if ($j.tool_input -and $j.tool_input.command) { $Command = [string]$j.tool_input.command }
            elseif ($j.command) { $Command = [string]$j.command }
        } catch { $Command = $raw }
    }
}

if (-not $Command) { exit 0 }

$branch = Get-CurrentBranch
$reason = Test-CommandSafety -Command $Command -Branch $branch
if ($reason) {
    Write-Err "BLOQUEADO por git-guard (rama '$branch'): $reason"
    Write-Err 'Politica: sin operaciones automaticas sobre main/develop, sin force push, sin secretos, sin comandos destructivos. Usa una rama feature/* y /deliver.'
    exit 2
}
exit 0
