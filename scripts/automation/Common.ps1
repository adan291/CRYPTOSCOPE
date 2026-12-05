# Funciones compartidas de la automatizacion de CRYPTOSCOPE.
# Compatible con Windows PowerShell 5.1. Solo ASCII (PS 5.1 lee los .ps1 sin BOM como ANSI).

$script:ProtectedBranches = @('main', 'master', 'develop')
$script:BaseBranch = 'develop'

function Test-ProtectedBranch {
    param([string]$Branch)
    return ($script:ProtectedBranches -contains $Branch)
}

function Test-FeatureBranch {
    param([string]$Branch)
    return [bool]($Branch -cmatch '^feature/[A-Za-z0-9][A-Za-z0-9._/-]*$')
}

function Get-CurrentBranch {
    $b = (& git rev-parse --abbrev-ref HEAD 2>$null)
    if ($LASTEXITCODE -ne 0) { return $null }
    return ([string]$b).Trim()
}

function Get-RepoRoot {
    $r = (& git rev-parse --show-toplevel 2>$null)
    if ($LASTEXITCODE -ne 0) { return $null }
    return ([string]$r).Trim()
}

function Test-HasChanges {
    $s = (& git status --porcelain 2>$null)
    return [bool]$s
}

function Find-Gh {
    $cmd = Get-Command gh -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $p = Join-Path $env:ProgramFiles 'GitHub CLI\gh.exe'
    if (Test-Path $p) { return $p }
    return $null
}

# ---------- Secretos ----------

$script:SecretPatterns = @(
    @{ Name = 'token de GitHub';        Regex = '\b(ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{30,}' },
    @{ Name = 'token fino de GitHub';   Regex = '\bgithub_pat_[A-Za-z0-9_]{20,}' },
    @{ Name = 'clave AWS';              Regex = '\bAKIA[0-9A-Z]{16}\b' },
    @{ Name = 'clave privada';          Regex = '-----BEGIN (RSA |EC |DSA |OPENSSH |PGP )?PRIVATE KEY' },
    @{ Name = 'token de Slack';         Regex = '\bxox[baprs]-[A-Za-z0-9-]{10,}' },
    @{ Name = 'clave de Google API';    Regex = '\bAIza[0-9A-Za-z_-]{35}\b' },
    @{ Name = 'clave estilo OpenAI';    Regex = '\bsk-(proj-)?[A-Za-z0-9_-]{32,}' },
    @{ Name = 'credencial asignada';    Regex = '(?i)\b(password|passwd|secret|api[_-]?key|access[_-]?token|auth[_-]?token)\b\s*[:=]\s*["''][^"''\s]{12,}["'']' }
)

$script:SecretFileRegex = '(^|[\\/])(\.env(\.[^\\/]+)?|id_rsa|id_ed25519|[^\\/]+\.(pem|key|pfx|p12|jks|keystore))$'
$script:SecretFileAllow = '\.env\.(example|sample|template)$'

function Find-SecretInText {
    param([string]$Text)
    if (-not $Text) { return $null }
    foreach ($p in $script:SecretPatterns) {
        if ($Text -match $p.Regex) { return $p.Name }
    }
    return $null
}

function Test-SecretFileName {
    param([string]$Path)
    if (-not $Path) { return $false }
    if ($Path -match $script:SecretFileAllow) { return $false }
    return [bool]($Path -match $script:SecretFileRegex)
}

# ---------- Guardia de comandos ----------

function Get-PositionalPushArgs {
    param([string[]]$Tokens)
    $pos = @()
    foreach ($t in $Tokens) {
        if ($t -and -not $t.StartsWith('-')) { $pos += $t }
    }
    return ,$pos
}

function Test-GitSegment {
    param([string]$Segment, [string]$Branch)
    $protected = Test-ProtectedBranch $Branch
    if ($Segment -notmatch '(?i)\bgit(\.exe)?\s+(?:(?:-[cC]\s+\S+|--[a-z-]+(?:=\S+)?)\s+)*([a-z-]+)(.*)$') { return $null }
    $sub = $Matches[2].ToLower()
    $rest = $Matches[3]
    $tokens = @($rest -split '\s+' | Where-Object { $_ })

    switch ($sub) {
        'push' {
            foreach ($t in $tokens) {
                if ($t -match '^(--force(-with-lease|-if-includes)?(=.*)?|--mirror|--delete|--prune|-[a-zA-Z]*[fd][a-zA-Z]*)$') {
                    return "git push con '$t' (force/borrado) no esta permitido."
                }
            }
            $pos = Get-PositionalPushArgs $tokens
            foreach ($p in $pos) {
                if ($p.StartsWith('+')) { return "Refspec con '+' (force push) no permitido: $p" }
                if ($p -match '^(.*:)?(refs/heads/)?(main|master|develop)$') { return "Push a rama protegida no permitido: $p" }
                if ($p -match '^(.*:)$|^:') { return "Push que borra una rama remota no permitido: $p" }
            }
            if ($protected -and ($pos.Count -le 1 -or $pos -contains 'HEAD')) {
                return "Push desde la rama protegida '$Branch' no permitido."
            }
        }
        { $_ -in 'commit', 'merge', 'rebase', 'cherry-pick', 'revert', 'am' } {
            if ($protected) { return "git $sub sobre la rama protegida '$Branch' no permitido. Usa una rama feature/* y /deliver." }
        }
        'reset' { if ($rest -match '(?i)--hard|--merge|--keep') { return 'git reset --hard esta bloqueado (destructivo).' } }
        'clean' { if ($rest -match '(?i)(^|\s)-[a-z]*f|--force') { return 'git clean -f esta bloqueado (destructivo).' } }
        'branch' { if (($rest -cmatch '(^|\s)-D(\s|$)') -or ($rest -match '(?i)--delete\s+--force|-d\s+--force|--force\s+--delete')) { return 'git branch -D esta bloqueado.' } }
        'stash' { if ($rest -match '(?i)\b(drop|clear)\b') { return 'git stash drop/clear esta bloqueado.' } }
        'checkout' { if ($rest -match '(^|\s)--\s+\.?(\s|$)|(^|\s)\.(\s|$)') { return 'git checkout descartando cambios esta bloqueado.' } }
        'restore' { if ($rest -match '(^|\s)\.(\s|$)|--source') { return 'git restore masivo esta bloqueado.' } }
        { $_ -in 'filter-branch', 'filter-repo', 'update-ref', 'reflog' } { return "git $sub esta bloqueado (reescribe historia)." }
        'add' {
            if ($rest -match '(^|\s)(-f|--force)(\s|$)') { return 'git add --force esta bloqueado (evita .gitignore).' }
            foreach ($t in $tokens) {
                if (Test-SecretFileName $t) { return "git add de un archivo sensible esta bloqueado: $t" }
            }
        }
    }
    if ($rest -match '(^|\s)--no-verify(\s|$)') { return '--no-verify esta prohibido.' }
    return $null
}

function Test-GhSegment {
    param([string]$Segment)
    if ($Segment -notmatch '(?i)\bgh(\.exe)?\s+(.*)$') { return $null }
    $rest = $Matches[2]
    if ($rest -match '(?i)^pr\s+merge\b')                         { return 'gh pr merge esta prohibido: el merge lo haces tu.' }
    if ($rest -match '(?i)^(repo|release|secret|variable|ruleset|label)\s+(delete|remove)\b') { return 'Borrado de recursos con gh esta bloqueado.' }
    if ($rest -match '(?i)^auth\s+(token|refresh|logout)\b|--show-token|(^|\s)-t(\s|$)') { return 'Exponer o cambiar credenciales de gh esta bloqueado.' }
    if ($rest -match '(?i)^api\b') {
        # Metodo efectivo: gh api cambia a POST si hay parametros (-f/-F/--field/--raw-field/--input)
        # y no se indica metodo. Solo se permite lectura (GET/HEAD) explicita o sin parametros.
        $method = $null
        if ($rest -cmatch '(?:^|\s)(?:-X|--method)[\s=]*["'']?([A-Za-z]+)') { $method = $Matches[1].ToUpper() }
        $hasParams = [bool]($rest -cmatch '(?:^|\s)(?:-[fF]|--field|--raw-field|--input)(?:[\s=]|\S|$)')
        if ($method -and $method -notin @('GET', 'HEAD')) { return "gh api con metodo $method esta bloqueado. Ejecutalo tu manualmente." }
        if (-not $method -and $hasParams) { return 'gh api con parametros (-f/-F/--field/--input) es POST implicito y esta bloqueado. Indica -X GET o ejecutalo tu manualmente.' }
    }
    if ($rest -match '(?i)(^|\s)--admin(\s|$)')                   { return '--admin esta prohibido.' }
    return $null
}

function Test-CommandSafety {
    param([string]$Command, [string]$Branch)
    if (-not $Command) { return $null }
    $secret = Find-SecretInText $Command
    if ($secret) { return "El comando contiene un posible secreto ($secret)." }
    if ($Command -match '(?i)(^|\s)--admin(\s|$)') { return '--admin esta prohibido.' }

    $segments = $Command -split '&&|\|\||;|\r?\n|\|'
    foreach ($seg in $segments) {
        $t = $seg.Trim()
        if (-not $t) { continue }
        $r = Test-GitSegment $t $Branch
        if ($r) { return $r }
        $r = Test-GhSegment $t
        if ($r) { return $r }
        if ($t -match '(?i)(^|\s)(rm|rmdir|rd|del|erase)\s+.*(-rf|-fr|-r\s+-f|-f\s+-r|/s\b|/q\b)') { return 'Borrado recursivo/forzado esta bloqueado.' }
        if ($t -match '(?i)\bRemove-Item\b' -and $t -match '(?i)-Recurse' -and $t -match '(?i)-Force') { return 'Remove-Item -Recurse -Force esta bloqueado.' }
        if ($t -match '(?i)\b(format|diskpart|mkfs)\b\s') { return 'Comando destructivo de disco bloqueado.' }
    }
    return $null
}

# ---------- Escaneo de diffs ----------

function Get-AddedLines {
    param([string[]]$DiffLines)
    return @($DiffLines | Where-Object { $_ -match '^\+' -and $_ -notmatch '^\+\+\+' })
}

function Find-DiffSecrets {
    param([string[]]$DiffLines)
    $found = @()
    foreach ($l in (Get-AddedLines $DiffLines)) {
        $n = Find-SecretInText $l
        if ($n) { $found += $n }
    }
    return @($found | Select-Object -Unique)
}

# ---------- Commits pendientes de integrar ----------
# Commits de HEAD que no estan en la base (origin/develop) ni en el upstream. Del mas antiguo al mas nuevo.
function Get-PendingCommitList {
    param([string]$Base = 'origin/develop')
    $list = @()
    & git rev-parse --verify --quiet $Base *> $null
    if ($LASTEXITCODE -eq 0) { $list += @(& git rev-list --reverse "$Base..HEAD" 2>$null) }
    else { $list += @(& git rev-list --reverse HEAD 2>$null) }
    & git rev-parse --verify --quiet '@{u}' *> $null
    if ($LASTEXITCODE -eq 0) { $list += @(& git rev-list --reverse '@{u}..HEAD' 2>$null) }
    return @($list | Where-Object { $_ } | Select-Object -Unique)
}
# Secretos introducidos por un commit concreto (aunque un commit posterior los retire).
function Find-CommitSecrets {
    param([string]$Sha)
    $problems = @()
    foreach ($f in @(& git show --name-only --format= -m --no-color $Sha 2>$null)) {
        if ($f -and (Test-SecretFileName $f)) { $problems += "Archivo sensible en commit $($Sha.Substring(0,7)): $f" }
    }
    $diff = @(& git show --format= -m --no-color --no-ext-diff $Sha 2>$null)
    foreach ($n in (Find-DiffSecrets $diff)) { $problems += "Posible secreto en commit $($Sha.Substring(0,7)): $n" }
    return $problems
}
function Write-Err {
    param([string]$Message)
    [Console]::Error.WriteLine($Message)
}
