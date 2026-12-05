# Pruebas Pester (compatibles con Pester 3.x y 5.x en sintaxis basica).
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$auto = Split-Path -Parent $here
. (Join-Path $auto 'Common.ps1')

# Valores falsos construidos en runtime para que secret-scan no marque este archivo.
$fakeTok = 'gh' + 'p_' + ('a' * 36)
$fakeKey = '-----BEGIN ' + 'RSA PRIVATE KEY-----'
$fakePwd = 'pass' + 'word = ' + [char]34 + ('x' * 16) + [char]34

Describe 'Test-FeatureBranch' {
    It 'acepta feature/*' { Test-FeatureBranch 'feature/login-api' | Should Be $true }
    It 'rechaza develop' { Test-FeatureBranch 'develop' | Should Be $false }
    It 'rechaza main' { Test-FeatureBranch 'main' | Should Be $false }
    It 'rechaza hotfix' { Test-FeatureBranch 'hotfix/x' | Should Be $false }
    It 'rechaza feature/ vacio' { Test-FeatureBranch 'feature/' | Should Be $false }
}

Describe 'Test-CommandSafety bloquea' {
    $cases = @(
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
        @('gh auth token', 'feature/x'),
        @('rm -rf /tmp/x', 'feature/x'),
        @('Remove-Item -Recurse -Force .\x', 'feature/x'),
        @(('echo ' + $fakeTok), 'feature/x'),
        @('git status; git push --force', 'feature/x')
    )
    foreach ($c in $cases) {
        It ("'" + $c[0] + "' en " + $c[1]) {
            Test-CommandSafety -Command $c[0] -Branch $c[1] | Should Not BeNullOrEmpty
        }
    }
}

Describe 'Test-CommandSafety permite' {
    $cases = @(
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
        @('gh auth status', 'feature/x'),
        @('mvn -B verify', 'feature/x')
    )
    foreach ($c in $cases) {
        It ("'" + $c[0] + "' en " + $c[1]) {
            Test-CommandSafety -Command $c[0] -Branch $c[1] | Should BeNullOrEmpty
        }
    }
}

Describe 'Secretos' {
    It 'detecta token de GitHub' { Find-SecretInText ('x ' + $fakeTok) | Should Not BeNullOrEmpty }
    It 'detecta clave privada' { Find-SecretInText $fakeKey | Should Not BeNullOrEmpty }
    It 'detecta credencial asignada' { Find-SecretInText $fakePwd | Should Not BeNullOrEmpty }
    It 'ignora texto normal' { Find-SecretInText 'el token de acceso es local' | Should BeNullOrEmpty }
    It 'marca .env' { Test-SecretFileName '.env' | Should Be $true }
    It 'marca *.pem' { Test-SecretFileName 'certs/a.pem' | Should Be $true }
    It 'permite .env.example' { Test-SecretFileName '.env.example' | Should Be $false }
    It 'solo mira lineas anadidas' {
        $d = @('+++ b/a.txt', ('-' + $fakePwd), '+hola')
        @(Find-DiffSecrets $d).Count | Should Be 0
    }
}

Describe 'Scripts en repo temporal' {
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('cs-test-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp | Out-Null
    Push-Location $tmp
    & git init -q -b develop 2>$null
    & git config user.email 't@t.t'
    & git config user.name 't'
    Set-Content a.txt 'uno'
    & git add -A; & git commit -q -m init

    It 'quality-gate sin cambios sale 0' {
        & powershell -NoProfile -File (Join-Path $auto 'quality-gate.ps1') | Out-Null
        $LASTEXITCODE | Should Be 0
    }
    It 'quality-gate con cambios y sin pom sale 0' {
        Set-Content a.txt 'dos'
        & powershell -NoProfile -File (Join-Path $auto 'quality-gate.ps1') | Out-Null
        $LASTEXITCODE | Should Be 0
    }
    It 'quality-gate con secreto sale 1' {
        Set-Content b.txt ('x ' + $fakeTok)
        & powershell -NoProfile -File (Join-Path $auto 'quality-gate.ps1') 2>&1 | Out-Null
        $LASTEXITCODE | Should Be 1
        Remove-Item b.txt
    }
    It 'git-guard bloquea commit en develop (exit 2)' {
        & powershell -NoProfile -File (Join-Path $auto 'git-guard.ps1') -Command 'git commit -m x' 2>&1 | Out-Null
        $LASTEXITCODE | Should Be 2
    }
    It 'git-guard lee JSON por stdin' {
        '{"tool_input":{"command":"git push --force"}}' | & powershell -NoProfile -File (Join-Path $auto 'git-guard.ps1') 2>&1 | Out-Null
        $LASTEXITCODE | Should Be 2
    }
    It 'deliver rechaza develop (exit 1)' {
        & powershell -NoProfile -File (Join-Path $auto 'deliver.ps1') -DryRun 2>&1 | Out-Null
        $LASTEXITCODE | Should Be 1
    }
    Pop-Location
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
