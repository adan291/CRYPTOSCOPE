# Pruebas Pester 5.5.0 del monitor completo con un gh simulado (sin red y sin Kiro).
BeforeAll {
    $script:auto = Split-Path -Parent $PSScriptRoot
    function script:Invoke-Ps {
        param([string]$Script, [string[]]$ScriptArgs = @())
        $ErrorActionPreference = 'Continue'
        $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $script:auto $Script)) + $ScriptArgs
        $o = '' | & powershell @a 2>&1
        return [pscustomobject]@{ Code = $LASTEXITCODE; Out = ($o | Out-String) }
    }
    function script:New-TempRepo {
        param([string]$Branch)
        $t = Join-Path ([IO.Path]::GetTempPath()) ('cs-e2e-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $t | Out-Null
        Push-Location $t
        & git init -q -b develop 2>$null
        & git config user.email 't@t.t'; & git config user.name 't'
        Set-Content a.txt 'uno'
        Set-Content .gitignore ".cryptoscope/`nmon.out`nmon.err"
        & git add -A; & git commit -q -m init
        if ($Branch) { & git checkout -q -b $Branch }
        return $t
    }
    # gh simulado: responde con JSON fijo segun CS_FAKE_SCENARIO (pending | clean).
    function script:New-FakeGh {
        $d = Join-Path ([IO.Path]::GetTempPath()) ('cs-fakegh-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $d | Out-Null
        $ps = @'
$a = ($args -join ' ')
$sha = ([string](& git rev-parse HEAD)).Trim()
$st = if ($env:CS_FAKE_SCENARIO -eq 'clean') { 'completed' } else { 'in_progress' }
if ($a -match '^pr list') { '[{"number":5,"state":"OPEN","headRefOid":"' + $sha + '","headRefName":"feature/x","baseRefName":"develop","url":"https://example.invalid/pull/5","updatedAt":"2026-01-01T00:00:00Z"}]'; exit 0 }
if ($a -match '^repo view') { '{"name":"r","owner":{"login":"o"}}'; exit 0 }
if ($a -match 'graphql') { '{"data":{"repository":{"pullRequest":{"reviewThreads":{"nodes":[]}}}}}'; exit 0 }
if ($a -match 'issues/5/comments') {
    $j = '{"code_review":{"commit_sha":"' + $sha + '","has_any_findings":false,"has_unresolved_findings":false,"status":"' + $st + '"}}'
    $body = '<!-- codex-review-state:v1 ' + $j + ' -->'
    '[[{"id":1,"user":{"login":"chatgpt-codex-connector[bot]","type":"Bot"},"updated_at":"2026-01-01T00:00:00Z","created_at":"2026-01-01T00:00:00Z","body":"' + $body.Replace('"', '\"') + '"}]]'; exit 0
}
if ($a -match 'pulls/5/(comments|reviews)') { '[[]]'; exit 0 }
if ($a -match '^pr view') { '{"statusCheckRollup":[{"__typename":"CheckRun","name":"Pester (Windows)","workflowName":"Automation CI","status":"COMPLETED","conclusion":"SUCCESS"}]}'; exit 0 }
if ($a -match '^pr comment') { exit 0 }
[Console]::Error.WriteLine("fake gh: comando no soportado: $a"); exit 1
'@
        [IO.File]::WriteAllText((Join-Path $d 'fakegh.ps1'), $ps)
        [IO.File]::WriteAllText((Join-Path $d 'gh.cmd'), "@echo off`r`npowershell -NoProfile -ExecutionPolicy Bypass -File `"%~dp0fakegh.ps1`" %*`r`n")
        return $d
    }
    function script:Start-MonitorProc {
        param([string]$Dir, [string]$FakeDir, [string]$Scenario, [string[]]$ExtraArgs = @())
        $env:CS_FAKE_SCENARIO = $Scenario
        $oldPath = $env:Path; $env:Path = "$FakeDir;$oldPath"
        try {
            $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $script:auto 'codex\Start-CodexMonitor.ps1')) + $ExtraArgs
            $proc = Start-Process powershell -ArgumentList $a -PassThru -WindowStyle Hidden -WorkingDirectory $Dir -RedirectStandardOutput (Join-Path $Dir 'mon.out') -RedirectStandardError (Join-Path $Dir 'mon.err')
            $null = $proc.Handle   # PS 5.1: sin esto ExitCode puede quedar nulo
            return $proc
        } finally { $env:Path = $oldPath }
    }
    $script:fake = New-FakeGh
}
AfterAll {
    Remove-Item $script:fake -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item Env:\CS_FAKE_SCENARIO -ErrorAction SilentlyContinue
}
Describe 'Monitor con gh simulado' {
    It 'revision limpia y comprobacion obligatoria OK: termina con 0' {
        $t = New-TempRepo 'feature/x'
        try {
            $p = Start-MonitorProc $t $script:fake 'clean' @('-IntervalSeconds', '10', '-TimeoutMinutes', '2')
            $p.WaitForExit(60000) | Should -BeTrue
            $p.ExitCode | Should -Be 0
            Get-Content (Join-Path $t 'mon.out') -Raw | Should -Match 'comprobaciones obligatorias superadas'
        } finally { Pop-Location; Remove-Item $t -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'si la rama activa cambia mientras espera, no actua y termina con 10' {
        $t = New-TempRepo 'feature/x'
        try {
            $p = Start-MonitorProc $t $script:fake 'pending' @('-IntervalSeconds', '10', '-TimeoutMinutes', '2')
            Start-Sleep -Seconds 5
            & git -C $t checkout -q develop
            $p.WaitForExit(60000) | Should -BeTrue
            $p.ExitCode | Should -Be 10
            Get-Content (Join-Path $t 'mon.out') -Raw | Should -Match 'la rama activa ya no es'
        } finally { Pop-Location; Remove-Item $t -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'Stop-CodexMonitor detiene un monitor en espera con codigo 13 y libera el lock' {
        $t = New-TempRepo 'feature/x'
        try {
            $p = Start-MonitorProc $t $script:fake 'pending' @('-IntervalSeconds', '10', '-TimeoutMinutes', '5')
            Start-Sleep -Seconds 6
            Test-Path (Join-Path $t '.cryptoscope\monitor.pid') | Should -BeTrue
            (Invoke-Ps 'codex\Stop-CodexMonitor.ps1').Code | Should -Be 0
            $p.WaitForExit(30000) | Should -BeTrue
            $p.ExitCode | Should -Be 13
            Test-Path (Join-Path $t '.cryptoscope\monitor.stop') | Should -BeFalse
        } finally { Pop-Location; Remove-Item $t -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'tiempo maximo agotado: termina con 11' {
        $t = New-TempRepo 'feature/x'
        try {
            $p = Start-MonitorProc $t $script:fake 'pending' @('-IntervalSeconds', '10', '-TimeoutMinutes', '1')
            $p.WaitForExit(120000) | Should -BeTrue
            $p.ExitCode | Should -Be 11
        } finally { Pop-Location; Remove-Item $t -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'Stop -Force termina un proceso que no responde usando monitor.pid (el lock es ilegible)' {
        $t = New-TempRepo 'feature/x'
        $lock = $null; $dummy = $null
        try {
            New-Item -ItemType Directory -Path (Join-Path $t '.cryptoscope') -Force | Out-Null
            $dummy = Start-Process powershell -ArgumentList @('-NoProfile', '-Command', 'Start-Sleep -Seconds 120') -PassThru -WindowStyle Hidden
            [IO.File]::WriteAllText((Join-Path $t '.cryptoscope\monitor.pid'), [string]$dummy.Id)
            $lock = New-Object System.IO.FileStream((Join-Path $t '.cryptoscope\monitor.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
            (Invoke-Ps 'codex\Stop-CodexMonitor.ps1' @('-Force')).Code | Should -Be 0
            $dummy.WaitForExit(10000) | Should -BeTrue
        } finally {
            if ($lock) { $lock.Dispose() }
            if ($dummy -and -not $dummy.HasExited) { $dummy.Kill() }
            Pop-Location; Remove-Item $t -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}
