# Pruebas Pester 5.5.0: hooks (esquema oficial), workflow de CI y control del monitor (sin red ni Kiro).
BeforeAll {
    $script:auto = Split-Path -Parent $PSScriptRoot
    $script:repo = Split-Path -Parent (Split-Path -Parent $script:auto)
    function script:Invoke-Ps {
        param([string]$Script, [string[]]$ScriptArgs = @())
        $ErrorActionPreference = 'Continue'
        $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $script:auto $Script)) + $ScriptArgs
        $o = '' | & powershell @a 2>&1
        return [pscustomobject]@{ Code = $LASTEXITCODE; Out = ($o | Out-String) }
    }
    function script:New-TempRepo {
        param([string]$Branch)
        $t = Join-Path ([IO.Path]::GetTempPath()) ('cs-mon-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $t | Out-Null
        Push-Location $t
        & git init -q -b develop 2>$null
        & git config user.email 't@t.t'; & git config user.name 't'
        Set-Content a.txt 'uno'
        & git add -A; & git commit -q -m init
        if ($Branch) { & git checkout -q -b $Branch }
        return $t
    }
}
Describe 'Hooks de Kiro cumplen el esquema oficial v1' {
    BeforeAll {
        $script:validTriggers = @('PromptSubmit', 'UserPromptSubmit', 'Stop', 'SubagentStop', 'SessionStart', 'SessionEnd', 'PreCompact', 'PostCompact', 'PreToolUse', 'PermissionRequest', 'PostToolUse', 'FileCreate', 'PostFileSave', 'FileSave', 'FileDelete', 'PreTaskExecution', 'PostTaskExecution')
        $script:hookFiles = @(Get-ChildItem (Join-Path $script:repo '.kiro\hooks') -Filter *.json)
    }
    It 'existen hooks' { $script:hookFiles.Count | Should -BeGreaterThan 0 }
    It 'cada archivo tiene version v1 y hooks[]' {
        foreach ($f in $script:hookFiles) {
            $j = Get-Content $f.FullName -Raw | ConvertFrom-Json
            $j.version | Should -Be 'v1'
            @($j.hooks).Count | Should -BeGreaterThan 0
        }
    }
    It 'cada hook tiene name, trigger valido (PascalCase) y action.type command con command' {
        foreach ($f in $script:hookFiles) {
            foreach ($h in @((Get-Content $f.FullName -Raw | ConvertFrom-Json).hooks)) {
                $h.name | Should -Not -BeNullOrEmpty
                $script:validTriggers | Should -Contain $h.trigger
                $h.action.type | Should -Be 'command'
                $h.action.command | Should -Not -BeNullOrEmpty
            }
        }
    }
    It 'timeout esta en hooks[].timeout y no dentro de action' {
        foreach ($f in $script:hookFiles) {
            foreach ($h in @((Get-Content $f.FullName -Raw | ConvertFrom-Json).hooks)) {
                $h.action.PSObject.Properties.Name | Should -Not -Contain 'timeout'
                $h.PSObject.Properties.Name | Should -Contain 'timeout'
                [int]$h.timeout | Should -BeGreaterThan 0
            }
        }
    }
    It 'quality-gate conserva 900 s y git-guard 20 s' {
        $q = (Get-Content (Join-Path $script:repo '.kiro\hooks\quality-gate.json') -Raw | ConvertFrom-Json).hooks[0]
        $g = (Get-Content (Join-Path $script:repo '.kiro\hooks\git-guard.json') -Raw | ConvertFrom-Json).hooks[0]
        [int]$q.timeout | Should -Be 900
        [int]$g.timeout | Should -Be 20
    }
    It 'git-guard usa la categoria oficial shell' {
        (Get-Content (Join-Path $script:repo '.kiro\hooks\git-guard.json') -Raw | ConvertFrom-Json).hooks[0].matcher | Should -Be 'shell'
    }
    It 'los scripts referenciados existen' {
        foreach ($f in $script:hookFiles) {
            foreach ($h in @((Get-Content $f.FullName -Raw | ConvertFrom-Json).hooks)) {
                $h.action.command -match '-File\s+(\S+)' | Should -BeTrue
                Test-Path (Join-Path $script:repo $Matches[1]) | Should -BeTrue
            }
        }
    }
}
Describe 'Workflow de GitHub Actions' {
    BeforeAll { $script:wf = Get-Content (Join-Path $script:repo '.github\workflows\automation-ci.yml') -Raw }
    It 'se ejecuta en pull_request hacia main y develop' {
        $script:wf | Should -Match 'pull_request:\s*\r?\n\s*branches:\s*\[main, develop\]'
    }
    It 'fija Pester 5.5.0' { $script:wf | Should -Match "PESTER_VERSION: '5\.5\.0'" }
    It 'corre en windows-latest' { $script:wf | Should -Match 'windows-latest' }
    It 'Maven solo se ejecuta si existe pom.xml' {
        $script:wf | Should -Match "steps\.detect\.outputs\.present == 'true'"
    }
    It 'no usa mecanismos de omision' { $script:wf | Should -Not -Match 'SKIP_GATE' }
    It 'run-tests exige Pester 5.5.0 y al menos una prueba' {
        $rt = Get-Content (Join-Path $script:auto 'run-tests.ps1') -Raw
        $rt | Should -Match "'5\.5\.0'"
        $rt | Should -Match 'TotalCount -lt 1'
    }
}
Describe 'Control del monitor' {
    It 'rechaza ramas que no son feature/* (exit 1)' {
        $t = New-TempRepo
        try { (Invoke-Ps 'codex\Start-CodexMonitor.ps1' @('-Once', '-DryRun')).Code | Should -Be 1 }
        finally { Pop-Location; Remove-Item $t -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'no permite mas de 3 ciclos ni intervalos fuera de rango' {
        $t = New-TempRepo 'feature/x'
        try {
            (Invoke-Ps 'codex\Start-CodexMonitor.ps1' @('-MaxCycles', '4', '-Once', '-DryRun')).Code | Should -Not -Be 0
            (Invoke-Ps 'codex\Start-CodexMonitor.ps1' @('-IntervalSeconds', '1', '-Once', '-DryRun')).Code | Should -Not -Be 0
        } finally { Pop-Location; Remove-Item $t -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'control de concurrencia: con el lock ocupado sale con 15' {
        $t = New-TempRepo 'feature/x'
        $lock = $null
        try {
            New-Item -ItemType Directory -Path (Join-Path $t '.cryptoscope') -Force | Out-Null
            $lock = New-Object System.IO.FileStream((Join-Path $t '.cryptoscope\monitor.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
            (Invoke-Ps 'codex\Start-CodexMonitor.ps1' @('-Once', '-DryRun')).Code | Should -Be 15
        } finally { if ($lock) { $lock.Dispose() }; Pop-Location; Remove-Item $t -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'Stop-CodexMonitor sin monitor activo no falla' {
        $t = New-TempRepo 'feature/x'
        try { (Invoke-Ps 'codex\Stop-CodexMonitor.ps1').Code | Should -Be 0 }
        finally { Pop-Location; Remove-Item $t -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'Stop-CodexMonitor crea la marca cuando hay monitor activo (lock ocupado)' {
        $t = New-TempRepo 'feature/x'
        $lock = $null
        try {
            New-Item -ItemType Directory -Path (Join-Path $t '.cryptoscope') -Force | Out-Null
            $lock = New-Object System.IO.FileStream((Join-Path $t '.cryptoscope\monitor.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
            $r = Invoke-Ps 'codex\Stop-CodexMonitor.ps1'
            $r.Code | Should -Be 2   # el "monitor" simulado no libera el lock
            Test-Path (Join-Path $t '.cryptoscope\monitor.stop') | Should -BeTrue
        } finally { if ($lock) { $lock.Dispose() }; Pop-Location; Remove-Item $t -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'una marca de parada preexistente se elimina al arrancar y no impide el arranque' {
        $t = New-TempRepo 'feature/x'
        try {
            New-Item -ItemType Directory -Path (Join-Path $t '.cryptoscope') -Force | Out-Null
            Set-Content (Join-Path $t '.cryptoscope\monitor.stop') 'x'
            # Sin remoto ni PR, el monitor llega a consultar GitHub y termina por error/humano (no por 13).
            $r = Invoke-Ps 'codex\Start-CodexMonitor.ps1' @('-Once', '-DryRun')
            $r.Code | Should -Not -Be 13
            $r.Code | Should -Not -Be 15
        } finally { Pop-Location; Remove-Item $t -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
Describe 'Procesos hijos en PowerShell 5.1' {
    It 'el monitor retiene el handle de cada proceso lanzado con Start-Process -PassThru (ExitCode fiable)' {
        $src = Get-Content (Join-Path $script:auto 'codex\Start-CodexMonitor.ps1') -Raw
        $starts = [regex]::Matches($src, 'Start-Process[^\r\n]*-PassThru').Count
        $handles = [regex]::Matches($src, '\$null = \$(p|proc)\.Handle').Count
        $starts | Should -BeGreaterThan 1
        $handles | Should -Be $starts
    }
}
Describe 'Perfil codex-fixer' {
    BeforeAll { $script:ag = Get-Content (Join-Path $script:repo '.kiro\agents\codex-fixer.json') -Raw | ConvertFrom-Json }
    It 'no ofrece shell ni web' {
        $script:ag.tools | Should -Not -Contain 'shell'
        $script:ag.tools | Should -Not -Contain 'web'
        $script:ag.tools | Should -Not -Contain '*'
    }
    It 'deniega shell y red por reglas' {
        @($script:ag.permissions.rules | Where-Object { $_.capability -eq 'shell' -and $_.effect -eq 'deny' }).Count | Should -Be 1
        @($script:ag.permissions.rules | Where-Object { $_.capability -eq 'web_fetch' -and $_.effect -eq 'deny' }).Count | Should -Be 1
    }
    It 'limita la escritura al repositorio y deniega el plano de control' {
        $w = @($script:ag.permissions.rules | Where-Object { $_.capability -eq 'fs_write' -and $_.effect -eq 'allow' })
        $w.Count | Should -Be 1
        $w[0].match | Should -Be @('./**')
        $d = @($script:ag.permissions.rules | Where-Object { $_.capability -eq 'fs_write' -and $_.effect -eq 'deny' })[0].match
        foreach ($x in '.github/**', '.kiro/**', 'AGENTS.md', 'docs/adr/**', 'scripts/automation/codex/**') { $d | Should -Contain $x }
    }
}