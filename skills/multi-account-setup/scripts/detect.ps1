# detect.ps1 - describe this machine for the multi-account-setup skill (Windows side).
# Prints one JSON object on stdout. Read-only: changes nothing.
$ErrorActionPreference = 'SilentlyContinue'
$onWindows = ($IsWindows -or $PSVersionTable.PSEdition -eq 'Desktop')
$root = Join-Path $HOME 'claude-profiles'
$bin = Join-Path $root '_bin'

function PsProfilePaths {
    if ($onWindows) {
        $docs = [Environment]::GetFolderPath('MyDocuments')
        return @((Join-Path $docs 'PowerShell\profile.ps1'), (Join-Path $docs 'WindowsPowerShell\profile.ps1'))
    }
    return @((Join-Path $HOME '.config/powershell/profile.ps1'))
}

function UserPathEntries {
    if (-not $onWindows) { return @() }
    $p = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (-not $p) { return @() }
    return @($p -split ';' | Where-Object { $_ } | ForEach-Object { [Environment]::ExpandEnvironmentVariables($_).TrimEnd('\') })
}

$psProfiles = PsProfilePaths

# Hand-written CLAUDE_CONFIG_DIR settings outside our block
$exports = @()
foreach ($f in $psProfiles) {
    if (-not (Test-Path $f)) { continue }
    $skip = $false; $n = 0
    foreach ($line in Get-Content $f) {
        $n++
        if ($line -match '^# BEGIN claude-multi-account') { $skip = $true; continue }
        if ($line -match '^# END claude-multi-account') { $skip = $false; continue }
        if (-not $skip -and $line -match '^[^#]*CLAUDE_CONFIG_DIR') { $exports += "${f}:$n" }
    }
}
if ($onWindows) {
    foreach ($scope in 'User', 'Machine') {
        $v = [Environment]::GetEnvironmentVariable('CLAUDE_CONFIG_DIR', $scope)
        if ($v) { $exports += "$scope environment variable = $v" }
    }
}

$real = Get-Command claude -CommandType Application -All |
    Where-Object { -not $_.Source.StartsWith($bin, [StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
$claudePath = if ($real) { $real.Source } else { '' }
$claudeVersion = ''
if ($real) { $claudeVersion = (& $real.Source --version 2>$null | Select-Object -First 1) -as [string] }

$userPath = UserPathEntries
$claudeInUserPath = $null; $binInUserPath = $null; $policy = $null
if ($onWindows) {
    $claudeInUserPath = [bool]($real -and ($userPath -contains (Split-Path $real.Source -Parent).TrimEnd('\')))
    $binInUserPath = [bool]($userPath -contains $bin.TrimEnd('\'))
    # skip the Process scope: the skill itself runs scripts with -ExecutionPolicy Bypass
    $policy = 'Undefined'
    $list = Get-ExecutionPolicy -List
    foreach ($scope in 'MachinePolicy', 'UserPolicy', 'CurrentUser', 'LocalMachine') {
        $v = (($list | Where-Object { "$($_.Scope)" -eq $scope }).ExecutionPolicy) -as [string]
        if ($v -and $v -ne 'Undefined') { $policy = $v; break }
    }
}

$defaultEmail = ''
if (Test-Path (Join-Path $HOME '.claude/.credentials.json')) {
    $m = Select-String -Path (Join-Path $HOME '.claude.json') -Pattern '"emailAddress"\s*:\s*"([^"]*)"' | Select-Object -First 1
    if ($m) { $defaultEmail = $m.Matches[0].Groups[1].Value }
}

$state = 'none'; $profiles = @()
$conf = Join-Path $root 'profiles.conf'
if (Test-Path $conf) {
    $state = 'skill'
    $profiles = @(Get-Content $conf | Where-Object { $_ -notmatch '^\s*#' -and $_ -match '\|' })
} elseif (Test-Path $root) { $state = 'manual' }

if ($onWindows) {
    $la = $env:LOCALAPPDATA
    $candidates = [ordered]@{
        chrome   = @("$la\Google\Chrome\User Data")
        brave    = @("$la\BraveSoftware\Brave-Browser\User Data")
        edge     = @("$la\Microsoft\Edge\User Data")
        chromium = @("$la\Chromium\User Data")
    }
} else {
    $c = Join-Path $HOME '.config'
    $candidates = [ordered]@{
        chrome = @("$c/google-chrome"); brave = @("$c/BraveSoftware/Brave-Browser")
        edge = @("$c/microsoft-edge"); chromium = @("$c/chromium")
    }
}
$browsers = @()
foreach ($id in $candidates.Keys) {
    foreach ($d in $candidates[$id]) {
        $ls = Join-Path $d 'Local State'
        if (-not (Test-Path -LiteralPath $ls)) { continue }
        $plist = $null
        try {
            $cache = (Get-Content -LiteralPath $ls -Raw -Encoding UTF8 | ConvertFrom-Json).profile.info_cache
            $plist = @($cache.PSObject.Properties | ForEach-Object { [ordered]@{ dir = $_.Name; name = $_.Value.name } })
        } catch { $plist = $null }
        $browsers += [ordered]@{ id = $id; user_data_dir = $d; local_state = $ls; profiles = $plist }
        break
    }
}

[ordered]@{
    os                   = $(if ($onWindows) { 'windows' } elseif ($IsMacOS) { 'macos' } else { 'linux' })
    shell                = 'powershell'
    powershell_version   = $PSVersionTable.PSVersion.ToString()
    ps_profiles          = $psProfiles
    rc_files             = @($psProfiles | Where-Object { Test-Path $_ })
    config_dir_env       = $(if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { '' })
    config_dir_exports   = $exports
    claude_path          = $claudePath
    claude_version       = $claudeVersion
    claude_in_user_path  = $claudeInUserPath
    bin_in_user_path     = $binInUserPath
    execution_policy     = $policy
    default_dir_exists   = [bool](Test-Path (Join-Path $HOME '.claude'))
    default_email        = $defaultEmail
    profiles_root_exists = [bool](Test-Path $root)
    install_state        = $state
    profiles             = $profiles
    browsers             = $browsers
} | ConvertTo-Json -Depth 6 -Compress
