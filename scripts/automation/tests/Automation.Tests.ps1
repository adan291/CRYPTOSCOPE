# Pruebas Pester 5.5.0 de la automatizacion (guardia, secretos, quality-gate, deliver).
BeforeDiscovery {
    $script:blockCases = @(
        @('git push --force origin feature/x', 'feature/x'),
        @('git push -f', 'feature/x'),
        @('git push origin +feature/x', 'feature/x'),
        @('git push --force-with-lease', 'feature/x'),
        @('git push origin HEAD:main', 'feature/x'),
        @('git push origin develop', 'feature/x'),
        @('git push', 'main'),
        @('git push origin --delete feature/x', 'feature/x'),
        @('git commit -m x', 'main'),
        @('git commit -m x', 'develop'),
        @('git merge feature/x', 'develop'),
        @('git reset --hard HEAD~1', 'feature/x'),
        @('git clean -fd', 'feature/x'),
        @('git branch -D feature/x', 'feature/y'),
        @('git commit --no-verify -m x', 'feature/x'),
        @('git add .env', 'feature/x'),
        @('git add -f build.key', 'feature/x'),
        @('gh pr merge 3', 'feature/x'),
        @('gh pr merge 3 --admin', 'feature/x'),
        @('gh api -X DELETE repos/a/b', 'feature/x'),
        @('gh api repos/o/r/issues -f title=test', 'feature/x'),
        @('gh api repos/o/r/issues -F title=test', 'feature/x'),
        @('gh api repos/o/r/issues --field title=test', 'feature/x'),
        @('gh api repos/o/r/issues --raw-field title=test', 'feature/x'),
        @('gh api graphql -f query=x', 'feature/x'),
        @('gh api repos/o/r --input body.json', 'feature/x'),
        @('gh api -XPOST repos/o/r/issues', 'feature/x'),
        @('gh api --method=PATCH repos/o/r', 'feature/x'),
        @('gh auth token', 'feature/x'),
        @('rm -rf /tmp/x', 'feature/x'),
        @('Remove-Item -Recurse -Force .\x', 'feature/x'),
        @('git status; git push --force', 'feature/x')
    )
    $script:allowCases = @(
        @('git status', 'main'),
        @('git diff --stat', 'develop'),
        @('git log --oneline -5', 'main'),
        @('git fetch origin', 'develop'),
        @('git pull --ff-only', 'develop'),
        @('git checkout -b feature/x', 'develop'),
        @('git switch feature/x', 'develop'),
        @('git add -A', 'feature/x'),
        @('git add .env.example', 'feature/x'),
        @('git commit -m "feat: x"', 'feature/x'),
        @('git push -u origin feature/x', 'feature/x'),
        @('git push', 'feature/x'),
        @('gh pr list', 'feature/x'),
        @('gh pr create --base develop', 'feature/x'),
        @('gh pr comment 1 --body "@codex review"', 'feature/x'),
        @('gh auth status', 'feature/x'),
        @('gh api repos/o/r/pulls/1/comments', 'feature/x'),
        @('gh api -X GET repos/o/r/issues -f state=open', 'feature/x'),
        @('gh api --method GET repos/o/r/issues -F per_page=5', 'feature/x'),
        @('mvn -B verify', 'feature/x')
    )
}
BeforeAll {
    $script:auto = Split-Path -Parent $PSScriptRoot
    . (Join-Path $script:auto 'Common.ps1')
    # Valores falsos construidos en runtime para que secret-scan no marque este archivo.
    $script:fakeTok = 'gh' + 'p_' + ('a' * 36)
    $script:fakeKey = '-----BEGIN ' + 'RSA PRIVATE KEY-----'
    $script:fakePwd = 'pass' + 'word = ' + [char]34 + ('x' * 16) + [char]34
    function script:Invoke-Ps {
        param([string]$Script, [string[]]$ScriptArgs = @(), [string]$StdIn)
        $ErrorActionPreference = 'Continue'
        $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $script:auto $Script)) + $ScriptArgs
        if ($PSBoundParameters.ContainsKey('StdIn')) { $o = $StdIn | & powershell @a 2>&1 } else { $o = '' | & powershell @a 2>&1 }
        return [pscustomobject]@{ Code = $LASTEXITCODE; Out = ($o | Out-String) }
    }
    function script:New-TempRepo {
        $t = Join-Path ([IO.Path]::GetTempPath()) ('cs-test-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $t | Out-Null
        Push-Location $t
        & git init -q -b develop 2>$null
        & git config user.email 't@t.t'
        & git config user.name 't'
        Set-Content a.txt 'uno'
        & git add -A; & git commit -q -m init
        return $t
    }
}
Describe 'Test-FeatureBranch' {
    It 'acepta feature/*' { Test-FeatureBranch 'feature/login-api' | Should -BeTrue }
    It 'rechaza develop' { Test-FeatureBranch 'develop' | Should -BeFalse }
    It 'rechaza main' { Test-FeatureBranch 'main' | Should -BeFalse }
    It 'rechaza hotfix' { Test-FeatureBranch 'hotfix/x' | Should -BeFalse }
    It 'rechaza feature/ vacio' { Test-FeatureBranch 'feature/' | Should -BeFalse }
}
Describe 'Test-CommandSafety (medida auxiliar, no frontera de seguridad)' {
    It "bloquea '<c>' en <b>" -ForEach ($script:blockCases | ForEach-Object { @{ c = $_[0]; b = $_[1] } }) {
        Test-CommandSafety -Command $c -Branch $b | Should -Not -BeNullOrEmpty
    }
    It "permite '<c>' en <b>" -ForEach ($script:allowCases | ForEach-Object { @{ c = $_[0]; b = $_[1] } }) {
        Test-CommandSafety -Command $c -Branch $b | Should -BeNullOrEmpty
    }
    It 'bloquea un token de GitHub en el comando' {
        Test-CommandSafety -Command ('echo ' + $script:fakeTok) -Branch 'feature/x' | Should -Not -BeNullOrEmpty
    }
}
Describe 'Secretos' {
    It 'detecta token de GitHub' { Find-SecretInText ('x ' + $script:fakeTok) | Should -Not -BeNullOrEmpty }
    It 'detecta clave privada' { Find-SecretInText $script:fakeKey | Should -Not -BeNullOrEmpty }
    It 'detecta credencial asignada' { Find-SecretInText $script:fakePwd | Should -Not -BeNullOrEmpty }
    It 'ignora texto normal' { Find-SecretInText 'el token de acceso es local' | Should -BeNullOrEmpty }
    It 'marca .env' { Test-SecretFileName '.env' | Should -BeTrue }
    It 'marca *.pem' { Test-SecretFileName 'certs/a.pem' | Should -BeTrue }
    It 'permite .env.example' { Test-SecretFileName '.env.example' | Should -BeFalse }
    It 'solo mira lineas anadidas' {
        $d = @('+++ b/a.txt', ('-' + $script:fakePwd), '+hola')
        @(Find-DiffSecrets $d).Count | Should -Be 0
    }
}
Describe 'Scripts en repo temporal' {
    BeforeAll { $script:tmp = New-TempRepo }
    AfterAll { Pop-Location; Remove-Item $script:tmp -Recurse -Force -ErrorAction SilentlyContinue }
    It 'quality-gate sin cambios ni commits pendientes sale 0' {
        (Invoke-Ps 'quality-gate.ps1' @('-Base', 'develop')).Code | Should -Be 0
    }
    It 'quality-gate con cambios y sin pom sale 0' {
        Set-Content a.txt 'dos'
        (Invoke-Ps 'quality-gate.ps1' @('-Base', 'develop')).Code | Should -Be 0
        & git checkout -q -- a.txt
    }
    It 'quality-gate con secreto sin commit sale 1' {
        Set-Content b.txt ('x ' + $script:fakeTok)
        (Invoke-Ps 'quality-gate.ps1' @('-Base', 'develop')).Code | Should -Be 1
        Remove-Item b.txt
    }
    It 'secret-scan detecta un secreto en un archivo nuevo de mas de 1 MiB (no lo omite)' {
        $lines = @('relleno de linea ordinaria para aumentar el tamano del archivo') * 25000
        [IO.File]::WriteAllLines((Join-Path $PWD 'dump.txt'), ($lines + ('x ' + $script:fakeTok)))
        (Get-Item dump.txt).Length | Should -BeGreaterThan 1MB
        (Invoke-Ps 'secret-scan.ps1' @('-Base', 'develop')).Code | Should -Be 1
        Remove-Item dump.txt
    }
    It 'secret-scan acepta un archivo nuevo grande y limpio' {
        $lines = @('relleno de linea ordinaria para aumentar el tamano del archivo') * 25000
        [IO.File]::WriteAllLines((Join-Path $PWD 'big.txt'), $lines)
        (Invoke-Ps 'secret-scan.ps1' @('-Base', 'develop')).Code | Should -Be 0
        Remove-Item big.txt
    }
    It 'git-guard bloquea commit en develop (exit 2)' {
        (Invoke-Ps 'git-guard.ps1' @('-Command', 'git commit -m x')).Code | Should -Be 2
    }
    It 'git-guard lee JSON por stdin' {
        (Invoke-Ps 'git-guard.ps1' -StdIn '{"tool_input":{"command":"git push --force"}}').Code | Should -Be 2
    }
    It 'deliver rechaza develop (exit 1)' {
        (Invoke-Ps 'deliver.ps1' @('-DryRun')).Code | Should -Be 1
    }
}
Describe 'Commits pendientes: el working tree limpio no exime de validar' {
    BeforeAll {
        $script:tmp2 = New-TempRepo
        & git checkout -q -b feature/t
        Set-Content leak.txt ('token = ' + $script:fakeTok)
        & git add -A; & git commit -q -m 'agrega secreto'
        & git rm -q leak.txt; & git commit -q -m 'retira secreto'
    }
    AfterAll { Pop-Location; Remove-Item $script:tmp2 -Recurse -Force -ErrorAction SilentlyContinue }
    It 'el working tree esta limpio' { (& git status --porcelain) | Should -BeNullOrEmpty }
    It 'Get-PendingCommitList devuelve los 2 commits' {
        @(Get-PendingCommitList -Base 'develop').Count | Should -Be 2
    }
    It 'secret-scan detecta un secreto anadido y retirado en commits posteriores' {
        (Invoke-Ps 'secret-scan.ps1' @('-Base', 'develop')).Code | Should -Be 1
    }
    It 'quality-gate valida commits pendientes aunque el tree este limpio (exit 1)' {
        (Invoke-Ps 'quality-gate.ps1' @('-Base', 'develop')).Code | Should -Be 1
    }
    It 'CRYPTOSCOPE_SKIP_GATE no omite el gate' {
        $env:CRYPTOSCOPE_SKIP_GATE = '1'
        try { (Invoke-Ps 'quality-gate.ps1' @('-Base', 'develop')).Code | Should -Be 1 }
        finally { Remove-Item Env:\CRYPTOSCOPE_SKIP_GATE -ErrorAction SilentlyContinue }
    }
    It 'el codigo del gate ya no menciona la variable de omision' {
        (Get-Content (Join-Path $script:auto 'quality-gate.ps1') -Raw) | Should -Not -Match 'if \(\$env:CRYPTOSCOPE_SKIP_GATE'
    }
}
Describe 'Commits pendientes limpios' {
    BeforeAll {
        $script:tmp3 = New-TempRepo
        & git checkout -q -b feature/ok
        Set-Content ok.txt 'hola'
        & git add -A; & git commit -q -m 'limpio'
    }
    AfterAll { Pop-Location; Remove-Item $script:tmp3 -Recurse -Force -ErrorAction SilentlyContinue }
    It 'quality-gate con commits pendientes limpios sale 0 y los menciona' {
        $r = Invoke-Ps 'quality-gate.ps1' @('-Base', 'develop')
        $r.Code | Should -Be 0
        $r.Out | Should -Match 'commits pendientes: 1'
    }
}
