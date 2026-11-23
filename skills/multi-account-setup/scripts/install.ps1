# install.ps1 - non-interactive installer for claude-multi-account (Windows: PowerShell + cmd).
# Mirrors install.sh. The multi-account-setup skill builds the command line.
#
# Full install (declarative: profiles.conf becomes exactly these lines; separate lines with ';'):
#   install.ps1 -Profiles 'name|dir|browser|browser_profile_dir;...' [-SeedFrom NAME]
#               [-SharedMemory SOURCE_NAME] [-Manual FILE] [-AddToPath] [-SetExecutionPolicy] [-DryRun]
#   dir: "default" (the existing ~/.claude), "new" (~/claude-profiles/<name>) or a path.
# Manage an existing install (one of): -Add LINE | -Remove NAME | -Rename OLD=NEW | -SetBrowser 'name|browser|dir'
#
# Prints one JSON line: {"ok":true,...} or {"ok":false,"error":"..."} (exit 1).
# -AddToPath and -SetExecutionPolicy change user settings: pass them only with the user's OK.
param(
    [string]$Profiles, [string]$SeedFrom, [string]$SharedMemory, [string]$Manual,
    [string]$Add, [string]$Remove, [string]$Rename, [string]$SetBrowser,
    [switch]$AddToPath, [switch]$SetExecutionPolicy, [switch]$DryRun
)
$ErrorActionPreference = 'Stop'
$onWindows = ($IsWindows -or $PSVersionTable.PSEdition -eq 'Desktop')
$Root = Join-Path $HOME 'claude-profiles'
$Bin = Join-Path $Root '_bin'
$Conf = Join-Path $Root 'profiles.conf'
$Src = $PSScriptRoot
$Reserved = 'default agents attach auth auto-mode doctor gateway import install logs mcp plugin plugins purge respawn rm setup-token stop kill ultrareview update upgrade config migrate-installer' -split ' '
$Browsers = 'chrome', 'brave', 'edge', 'chromium'
$Utf8 = New-Object System.Text.UTF8Encoding($false)

function Out-Json($obj) { $obj | ConvertTo-Json -Depth 5 -Compress }
function Fail([string]$msg) { Write-Output (Out-Json ([ordered]@{ ok = $false; error = $msg })); exit 1 }
function Fields([string]$line) { @($line -split '\|', 4) + @('', '', '', '') | Select-Object -First 4 }
function Norm([string]$p) { [IO.Path]::GetFullPath($p).TrimEnd('\', '/') }
function Expand([string]$d) {
    if ($d -eq 'default') { return (Norm (Join-Path $HOME '.claude')) }
    if ($d -like '~/*' -or $d -like '~\*') { return (Norm (Join-Path $HOME $d.Substring(2))) }
    return (Norm $d)
}

# Text files keep their encoding (Windows PowerShell 5.1 reads BOM-less files as ANSI).
function Read-Text([string]$path) {
    $bytes = [IO.File]::ReadAllBytes($path)
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $enc = New-Object System.Text.UTF8Encoding($true) }
    elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) { $enc = New-Object System.Text.UnicodeEncoding($false, $true) }
    elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF) { $enc = New-Object System.Text.UnicodeEncoding($true, $true) }
    elseif ($PSVersionTable.PSEdition -eq 'Desktop') { $enc = [System.Text.Encoding]::Default }
    else { $enc = New-Object System.Text.UTF8Encoding($false) }
    $text = $enc.GetString($bytes)
    if ($text.Length -gt 0 -and $text[0] -eq [char]0xFEFF) { $text = $text.Substring(1) }
    return @{ Text = $text; Encoding = $enc }
}
function Block-Broken([string]$text) {
    ([regex]::Matches($text, '(?m)^# BEGIN claude-multi-account').Count) -ne ([regex]::Matches($text, '(?m)^# END claude-multi-account').Count)
}

# User PATH read and written raw, so %VAR% entries stay %VAR%.
function Get-UserPathRaw {
    $k = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment')
    try { return [string]$k.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) } finally { $k.Close() }
}
function Set-UserPathRaw([string]$value) {
    $k = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
    try { $k.SetValue('Path', $value, [Microsoft.Win32.RegistryValueKind]::ExpandString) } finally { $k.Close() }
    # any SetEnvironmentVariable at User scope broadcasts WM_SETTINGCHANGE, so new windows see the PATH
    [Environment]::SetEnvironmentVariable('CMA_PATH_REFRESH', '1', 'User')
    [Environment]::SetEnvironmentVariable('CMA_PATH_REFRESH', $null, 'User')
}
function Normalize([string]$line) {
    $f = Fields $line
    if ($f[1] -eq 'new') { $f[1] = "~/claude-profiles/$($f[0])" }
    return ($f -join '|')
}
function Read-Conf {
    if (-not (Test-Path $Conf)) { return @() }
    @(Get-Content $Conf | Where-Object { $_ -notmatch '^\s*#' -and $_ -match '\|' } | ForEach-Object { $_.TrimEnd("`r") })
}

$ops = @(@($Add, $Remove, $Rename, $SetBrowser) | Where-Object { $_ })
if ($ops.Count -gt 1) { Fail 'only one of -Add/-Remove/-Rename/-SetBrowser at a time' }
if ($Profiles -and $ops.Count) { Fail '-Profiles cannot be combined with a manage option' }
if (-not $Profiles -and -not $ops.Count) { Fail 'nothing to do: pass -Profiles or a manage option' }

# ---- build the new list of conf lines ----------------------------------------
$lines = New-Object System.Collections.Generic.List[string]
$renFrom = $null; $renTo = $null; $moveFolder = $false
if ($Profiles) {
    foreach ($l in ($Profiles -split ';')) { if ($l.Trim()) { $lines.Add((Normalize $l.Trim())) } }
} else {
    if (-not (Test-Path $Conf)) { Fail "no existing install ($Conf missing); run a full install with -Profiles first" }
    foreach ($l in Read-Conf) { $lines.Add($l) }
    if ($Add) { $lines.Add((Normalize $Add)) }
    elseif ($Remove) {
        $idx = -1; for ($k = 0; $k -lt $lines.Count; $k++) { if ((Fields $lines[$k])[0] -ceq $Remove) { $idx = $k } }
        if ($idx -lt 0) { Fail "profile '$Remove' does not exist" }
        $lines.RemoveAt($idx)
    } elseif ($Rename) {
        $renFrom, $renTo = $Rename -split '=', 2
        $found = $false
        for ($k = 0; $k -lt $lines.Count; $k++) {
            $f = Fields $lines[$k]
            if ($f[0] -ceq $renFrom) {
                $found = $true
                if ((Expand $f[1]) -eq (Norm (Join-Path $Root $renFrom))) { $f[1] = "~/claude-profiles/$renTo"; $moveFolder = $true }
                $f[0] = $renTo; $lines[$k] = $f -join '|'
            }
        }
        if (-not $found) { Fail "profile '$renFrom' does not exist" }
    } elseif ($SetBrowser) {
        $s = Fields $SetBrowser; $found = $false
        for ($k = 0; $k -lt $lines.Count; $k++) {
            $f = Fields $lines[$k]
            if ($f[0] -ceq $s[0]) { $found = $true; $f[2] = $s[1]; $f[3] = $s[2]; $lines[$k] = $f -join '|' }
        }
        if (-not $found) { Fail "profile '$($s[0])' does not exist" }
    }
}

# ---- validate ---------------------------------------------------------------
if ($lines.Count -eq 0) { Fail 'at least one profile is required' }
$names = @{}; $pairs = @{}; $defaults = 0
foreach ($l in $lines) {
    $n, $d, $b, $p = Fields $l
    if ($n -cnotmatch '^[a-z0-9][a-z0-9-]{0,23}$') { Fail "invalid profile name '$n' (use lowercase letters, digits and '-', up to 24 chars)" }
    if ($Reserved -contains $n) { Fail "'$n' is reserved (it is a claude subcommand)" }
    if ($names.ContainsKey($n)) { Fail "profile name '$n' used twice" }
    $names[$n] = $true
    if (-not $d) { Fail "profile '$n' has no config dir" }
    if ($d -eq 'default') { $defaults++ }
    if ($b -or $p) {
        if (-not ($b -and $p)) { Fail "profile '$n': browser and browser profile folder go together" }
        if ($Browsers -notcontains $b) { Fail "profile '$n': unknown browser '$b' (chrome, brave, edge, chromium)" }
        if ($pairs.ContainsKey("$b|$p")) { Fail "browser profile '$p' of $b is linked to two accounts; each account needs its own browser profile" }
        $pairs["$b|$p"] = $true
    }
}
if ($defaults -gt 1) { Fail 'only one profile can use the default ~/.claude' }
function DirOf([string]$name) { foreach ($l in $lines) { $f = Fields $l; if ($f[0] -ceq $name) { return (Expand $f[1]) } }; return $null }
if ($SeedFrom -and -not (DirOf $SeedFrom)) { Fail "-SeedFrom: no profile '$SeedFrom'" }
if ($SharedMemory -and -not (DirOf $SharedMemory)) { Fail "-SharedMemory: no profile '$SharedMemory'" }
if ($Manual -and -not (Test-Path $Manual)) { Fail "-Manual: file not found: $Manual" }
if ($moveFolder -and (Test-Path (Join-Path $Root $renTo))) { Fail "folder $(Join-Path $Root $renTo) already exists" }

if ($onWindows) {
    $docs = [Environment]::GetFolderPath('MyDocuments')
    $psProfiles = @((Join-Path $docs 'PowerShell\profile.ps1'), (Join-Path $docs 'WindowsPowerShell\profile.ps1'))
} else { $psProfiles = @((Join-Path $HOME '.config/powershell/profile.ps1')) }
if (-not $ops.Count) {
    foreach ($pf in $psProfiles) {
        if ((Test-Path $pf) -and (Block-Broken (Read-Text $pf).Text)) {
            Fail "$pf has a '# BEGIN claude-multi-account' line without its matching '# END' (or the reverse); fix it by hand first"
        }
    }
}

if ($DryRun) { Write-Output (Out-Json ([ordered]@{ ok = $true; dry_run = $true; profiles = @($lines) })); exit 0 }

# ---- apply ------------------------------------------------------------------
$created = @(); $rcDone = @(); $backups = @(); $pathUpdated = $false; $cmdWrapper = $false; $policySet = $false
try {
    New-Item -ItemType Directory -Force -Path $Bin | Out-Null
    if ((Resolve-Path $Src).Path -ne (Resolve-Path $Bin).Path) {
        foreach ($f in 'claude-profiles.ps1', 'install.ps1', 'uninstall.ps1', 'cma-entry.ps1', 'ccl.cmd', 'ccp.cmd', 'ccb.cmd', 'ccw.cmd', 'ccn.cmd', 'new-claude-profile.cmd') {
            $s = Join-Path $Src $f
            if (Test-Path $s) { Copy-Item $s (Join-Path $Bin $f) -Force }
        }
    }
    if ($onWindows) { Get-ChildItem $Bin -File | Unblock-File -ErrorAction SilentlyContinue }

    if ($moveFolder -and (Test-Path (Join-Path $Root $renFrom))) {
        $oldDir = Norm (Join-Path $Root $renFrom); $newDir = Norm (Join-Path $Root $renTo)
        Rename-Item $oldDir $renTo
        # shared-memory links pointing into the old folder follow it
        foreach ($l in $lines) {
            $pj = Join-Path (Expand (Fields $l)[1]) 'projects'
            if (-not (Test-Path $pj)) { continue }
            foreach ($proj in Get-ChildItem $pj -Directory -Force) {
                $m = Get-Item (Join-Path $proj.FullName 'memory') -Force -ErrorAction SilentlyContinue
                if (-not $m -or -not $m.LinkType) { continue }
                $t = @($m.Target)[0]
                if ($t -and (Norm $t).StartsWith($oldDir + [IO.Path]::DirectorySeparatorChar)) {
                    $nt = $newDir + (Norm $t).Substring($oldDir.Length)
                    $m.Delete()
                    if ($onWindows) { New-Item -ItemType Junction -Path $m.FullName -Target $nt | Out-Null }
                    else { New-Item -ItemType SymbolicLink -Path $m.FullName -Target $nt | Out-Null }
                }
            }
        }
    }
    $last = Join-Path $Root '.last-profile'
    if ($renFrom -and (Test-Path $last) -and ((Get-Content $last -TotalCount 1) -ceq $renFrom)) { Set-Content $last $renTo }

    $text = "# claude-multi-account profiles: name|config_dir|browser|browser_profile_dir`n" +
        "# config_dir `"default`" = the original ~/.claude. Order = number in the picker.`n" +
        (($lines | ForEach-Object { "$_`n" }) -join '')
    [IO.File]::WriteAllText($Conf, $text, $Utf8)

    function Rewrite-Paths([string]$file, [string]$from, [string]$to) {
        $c = [IO.File]::ReadAllText($file)
        # raw, JSON-escaped (\\) and forward-slash spellings; repeats are harmless
        $pairs = @(
            , @($from, $to)
            , @($from.Replace('\', '\\'), $to.Replace('\', '\\'))
            , @($from.Replace('\', '/'), $to.Replace('\', '/'))
        )
        foreach ($v in $pairs) {
            foreach ($sep in '"', '/', '\') { $c = $c.Replace($v[0] + $sep, $v[1] + $sep) }
        }
        [IO.File]::WriteAllText($file, $c, $Utf8)
    }

    $seedDir = if ($SeedFrom) { DirOf $SeedFrom } else { $null }
    foreach ($l in $lines) {
        $f = Fields $l
        if ($f[1] -eq 'default') { continue }
        $full = Expand $f[1]
        if (Test-Path $full) { continue }
        New-Item -ItemType Directory -Force -Path $full | Out-Null
        $created += $full
        if ($seedDir -and $seedDir -ne $full -and (Test-Path $seedDir)) {
            foreach ($item in @('settings.json', 'CLAUDE.md', 'keybindings.json') + @(Get-ChildItem $seedDir -Filter 'statusline*' -File | ForEach-Object Name)) {
                $s = Join-Path $seedDir $item
                if (Test-Path $s -PathType Leaf) { Copy-Item $s (Join-Path $full $item) }
            }
            foreach ($sub in 'skills', 'commands', 'agents', 'hooks', 'plugins') {
                $s = Join-Path $seedDir $sub
                if (Test-Path $s -PathType Container) { Copy-Item $s $full -Recurse }
            }
            $settings = Join-Path $full 'settings.json'
            if (Test-Path $settings) { Rewrite-Paths $settings $seedDir $full }
            $pl = Join-Path $full 'plugins'
            if (Test-Path $pl) { Get-ChildItem $pl -Filter '*.json' -File | ForEach-Object { Rewrite-Paths $_.FullName $seedDir $full } }
        }
    }

    if ($SharedMemory) {
        $key = $HOME -replace '[^A-Za-z0-9]', '-'
        $srcMem = Join-Path (Join-Path (Join-Path (DirOf $SharedMemory) 'projects') $key) 'memory'
        New-Item -ItemType Directory -Force -Path $srcMem | Out-Null
        foreach ($l in $lines) {
            $f = Fields $l
            if ($f[0] -ceq $SharedMemory) { continue }
            $t = Join-Path (Join-Path (Join-Path (Expand $f[1]) 'projects') $key) 'memory'
            New-Item -ItemType Directory -Force -Path (Split-Path $t -Parent) | Out-Null
            $existing = Get-Item $t -Force -ErrorAction SilentlyContinue
            if ($existing) {
                if ($existing.LinkType) { $existing.Delete() }
                else { Rename-Item $t ("memory.before-link-" + (Get-Date -Format 'yyyyMMddHHmmss')) }
            }
            if ($onWindows) { New-Item -ItemType Junction -Path $t -Target $srcMem | Out-Null }
            else { New-Item -ItemType SymbolicLink -Path $t -Target $srcMem | Out-Null }
        }
    }

    if (-not $ops.Count) {
        $block = "# BEGIN claude-multi-account`n" +
            "`$cmaRuntime = Join-Path `$HOME 'claude-profiles/_bin/claude-profiles.ps1'`n" +
            "if (Test-Path `$cmaRuntime) { . `$cmaRuntime }`n" +
            "# END claude-multi-account`n"
        foreach ($pf in $psProfiles) {
            New-Item -ItemType Directory -Force -Path (Split-Path $pf -Parent) | Out-Null
            $old = ''
            # new files: UTF-8 with BOM on Windows, so both PowerShell 5.1 and 7 read them right
            $enc = if ($onWindows) { New-Object System.Text.UTF8Encoding($true) } else { $Utf8 }
            if (Test-Path $pf) {
                $bk = "$pf.bak-claude-multi-account-" + (Get-Date -Format 'yyyyMMddHHmmss')
                $k = 2; $base = $bk; while (Test-Path $bk) { $bk = "$base-$k"; $k++ }
                Copy-Item $pf $bk; $backups += $bk
                $r = Read-Text $pf
                $old = $r.Text; $enc = $r.Encoding
                $old = [regex]::Replace($old, '(?ms)^# BEGIN claude-multi-account\r?\n.*?^# END claude-multi-account\r?\n?', '')
                if ($old -and -not $old.EndsWith("`n")) { $old += "`n" }
            }
            [IO.File]::WriteAllText($pf, $old + $block, $enc)
            $rcDone += $pf
        }
    }

    if ($AddToPath -and $onWindows) {
        $entries = @((Get-UserPathRaw) -split ';' | Where-Object { $_ })
        if (-not ($entries | Where-Object { [Environment]::ExpandEnvironmentVariables($_).TrimEnd('\') -ieq $Bin.TrimEnd('\') })) {
            Set-UserPathRaw ((@($Bin) + $entries) -join ';')
            $pathUpdated = $true
        }
        # claude.cmd only wins in cmd when the real claude also lives in the user PATH
        $real = Get-Command claude -CommandType Application -All -ErrorAction SilentlyContinue |
            Where-Object { -not $_.Source.StartsWith($Bin, [StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
        $expanded = @($entries | ForEach-Object { [Environment]::ExpandEnvironmentVariables($_).TrimEnd('\') })
        if ($real -and ($expanded -contains (Split-Path $real.Source -Parent).TrimEnd('\'))) {
            Copy-Item (Join-Path $Src 'claude.cmd') (Join-Path $Bin 'claude.cmd') -Force
            $cmdWrapper = $true
        }
    }

    if ($SetExecutionPolicy -and $onWindows) {
        Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned -Force
        $policySet = $true
    }

    if ($Manual) { Copy-Item $Manual (Join-Path $Root 'MANUAL.md') -Force }
} catch {
    Fail "$($_.Exception.Message)"
}

Write-Output (Out-Json ([ordered]@{
    ok = $true; profiles = @($lines); rc_files = @($rcDone); backups = @($backups); created = @($created)
    path_updated = $pathUpdated; cmd_claude_wrapper = $cmdWrapper; execution_policy_set = $policySet
}))
