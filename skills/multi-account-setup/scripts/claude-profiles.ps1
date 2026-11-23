# claude-profiles.ps1 - several Claude Code accounts side by side (PowerShell 5.1 and 7).
# Installed by the multi-account-setup skill; dot-sourced from the PowerShell profile.
# cmd.exe reaches these functions through the *.cmd shims next to this file.
#
#   claude [profile] [args]   open Claude Code in that account (no profile: picker)
#   claude work -s            -s = --dangerously-skip-permissions
#   ccp [profile]             pin a profile for this terminal
#   ccl                       list profiles and the account logged in on each
#   ccb [profile]             open the browser profile linked to that account
#   ccw [profile] [args]      browser + Claude Code (--chrome) together
#   ccn [profile]             new clean terminal window (no inherited session vars)
#   new-claude-profile <name> [browser] [browser_profile_dir]
#
# Registry: <root>\profiles.conf, one line per profile: name|config_dir|browser|browser_profile_dir
# config_dir "default" = the original ~/.claude (CLAUDE_CONFIG_DIR left unset).

$script:CmaOnWindows = ($IsWindows -or $PSVersionTable.PSEdition -eq 'Desktop')

function _CmaRoot {
    if ($env:CLAUDE_PROFILES_ROOT) { return $env:CLAUDE_PROFILES_ROOT }
    return (Join-Path $HOME 'claude-profiles')
}

function _CmaProfiles {
    $conf = Join-Path (_CmaRoot) 'profiles.conf'
    if (-not (Test-Path $conf)) { return @() }
    $list = @()
    foreach ($line in Get-Content $conf) {
        if ($line -match '^\s*#' -or $line -notmatch '\|') { continue }
        $p = @($line.TrimEnd("`r") -split '\|', 4) + @('', '', '')
        $list += [pscustomobject]@{ Name = $p[0]; Dir = $p[1]; Browser = $p[2]; BrowserProfile = $p[3] }
    }
    return $list
}

function _CmaGet([string]$name) { _CmaProfiles | Where-Object { $_.Name -ceq $name } | Select-Object -First 1 }

function _CmaResolve([string]$want) {
    if (-not $want) { return $null }
    $all = @(_CmaProfiles)
    $hit = $all | Where-Object { $_.Name -ceq $want } | Select-Object -First 1
    if ($hit) { return $hit.Name }
    if ($want -match '^\d+$') {
        $n = [int]$want
        if ($n -ge 1 -and $n -le $all.Count) { return $all[$n - 1].Name }
    }
    return $null
}

function _CmaDir([string]$name) {
    $d = (_CmaGet $name).Dir
    if ($d -eq 'default') { return 'default' }
    if ($d -like '~/*' -or $d -like '~\*') { $d = Join-Path $HOME $d.Substring(2) }
    return [IO.Path]::GetFullPath($d).TrimEnd('\', '/')
}

function _CmaEmail([string]$name) {
    $d = _CmaDir $name
    if ($d -eq 'default') { $cred = Join-Path $HOME '.claude/.credentials.json'; $json = Join-Path $HOME '.claude.json' }
    else { $cred = Join-Path $d '.credentials.json'; $json = Join-Path $d '.claude.json' }
    if (-not (Test-Path $cred)) { return '(not logged in)' }
    if (Test-Path $json) {
        $m = Select-String -Path $json -Pattern '"emailAddress"\s*:\s*"([^"]*)"' | Select-Object -First 1
        if ($m) { return $m.Matches[0].Groups[1].Value }
    }
    return '(logged in, account unknown)'
}

function _CmaLast {
    $f = Join-Path (_CmaRoot) '.last-profile'
    if (Test-Path $f) {
        $r = _CmaResolve ((Get-Content $f -TotalCount 1) -as [string]).Trim()
        if ($r) { return $r }
    }
    return (@(_CmaProfiles) | Select-Object -First 1).Name
}

function _CmaSelect {
    $all = @(_CmaProfiles)
    if ($all.Count -eq 0) { Write-Host "No profiles in $(Join-Path (_CmaRoot) 'profiles.conf')"; return $null }
    $def = _CmaLast
    if ($all.Count -eq 1 -or [Console]::IsInputRedirected) { return $def }
    for ($try = 0; $try -lt 3; $try++) {
        ccl
        $ans = Read-Host "  Profile (Enter = $def)"
        if (-not $ans) { $ans = $def }
        $r = _CmaResolve $ans
        if ($r) { return $r }
        Write-Host "  No profile '$ans'." -ForegroundColor Yellow
    }
    return $null
}

function _CmaRealClaude {
    $bin = Join-Path (_CmaRoot) '_bin'
    Get-Command claude -CommandType Application -All -ErrorAction SilentlyContinue |
        Where-Object { -not $_.Source.StartsWith($bin, [StringComparison]::OrdinalIgnoreCase) } |
        Select-Object -First 1
}

function _CmaSetTitle([string]$text) { try { $Host.UI.RawUI.WindowTitle = $text } catch { } }

function ccl {
    Write-Host ''
    Write-Host '  Claude Code profiles'
    $i = 0
    foreach ($p in _CmaProfiles) {
        $i++
        $mark = if ($p.Name -ceq $env:CLAUDE_PROFILE) { '*' } else { ' ' }
        Write-Host ('   {0} [{1}] {2,-14} {3}' -f $mark, $i, $p.Name, (_CmaEmail $p.Name))
    }
    Write-Host ''
}

function ccp {
    $p = if ($args.Count -gt 0) { _CmaResolve "$($args[0])" } else { _CmaSelect }
    if (-not $p) {
        if ($args.Count -gt 0) { Write-Host "Profile '$($args[0])' not found."; ccl }
        return
    }
    $env:CLAUDE_PROFILE = $p
    Set-Content -Path (Join-Path (_CmaRoot) '.last-profile') -Value $p -ErrorAction SilentlyContinue
    _CmaSetTitle "Claude [$p]"
    Write-Host "  profile pinned in this terminal: $p -> $(_CmaEmail $p)"
}

# PowerShell removes a bare `--` from a function's arguments; put it back where it was typed.
function _CmaRestoreDoubleDash($inv, [object[]]$argv) {
    if ($argv -contains '--' -or -not $inv.Line -or $inv.Line -notmatch '(^|\s)--(\s|$)') { return $argv }
    try {
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($inv.Line, [ref]$null, [ref]$null)
        $cmd = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true) |
            Where-Object { $_.Extent.StartColumnNumber -eq $inv.OffsetInLine } | Select-Object -First 1
        if (-not $cmd) { return $argv }
        $elems = @($cmd.CommandElements | Select-Object -Skip 1)
        $dd = @(for ($k = 0; $k -lt $elems.Count; $k++) { if ($elems[$k].Extent.Text -eq '--') { $k } })
        # only when every typed word maps to one argument (no splatting, no arrays)
        if ($dd.Count -ne 1 -or $elems.Count -ne $argv.Count + 1) { return $argv }
        $at = $dd[0]
        return @($argv | Select-Object -First $at) + @('--') + @($argv | Select-Object -Skip $at)
    } catch { return $argv }
}

function claude {
    $rest = @(_CmaRestoreDoubleDash $MyInvocation @($args))
    $p = $null
    if ($rest.Count -gt 0 -and "$($rest[0])" -notlike '-*') {
        $p = _CmaResolve "$($rest[0])"
        if ($p) { $rest = @($rest | Select-Object -Skip 1) }
    }
    if (-not $p -and $env:CLAUDE_PROFILE) { $p = _CmaResolve $env:CLAUDE_PROFILE }
    $real = _CmaRealClaude
    if (-not $real) { Write-Host 'Claude Code (claude) not found on PATH.'; return }
    # Called by another program (no console input) without a profile: stay out of the way.
    if (-not $p -and [Console]::IsInputRedirected) { & $real.Source @rest; return }
    if (-not $p) { $p = _CmaSelect; if (-not $p) { return } }
    # -s = --dangerously-skip-permissions, only among the session's own options:
    # not after a subcommand (`mcp add -s user`) and not after `--`.
    if ($rest.Count -gt 0 -and "$($rest[0])" -like '-*') {
        $seenDd = $false
        $rest = @($rest | ForEach-Object {
            if ($_ -ceq '--') { $seenDd = $true }
            if (-not $seenDd -and $_ -ceq '-s') { '--dangerously-skip-permissions' } else { $_ }
        })
    }

    Write-Host "  [$p] $(_CmaEmail $p)" -ForegroundColor DarkGray
    $old = $env:CLAUDE_CONFIG_DIR
    $d = _CmaDir $p
    try {
        if ($d -eq 'default') { Remove-Item Env:CLAUDE_CONFIG_DIR -ErrorAction SilentlyContinue }
        else { $env:CLAUDE_CONFIG_DIR = $d }
        Set-Content -Path (Join-Path (_CmaRoot) '.last-profile') -Value $p -ErrorAction SilentlyContinue
        _CmaSetTitle "Claude [$p] - $(_CmaEmail $p)"
        & $real.Source @rest
    } finally {
        if ($null -eq $old) { Remove-Item Env:CLAUDE_CONFIG_DIR -ErrorAction SilentlyContinue }
        else { $env:CLAUDE_CONFIG_DIR = $old }
    }
}

function _CmaBrowserExe([string]$id) {
    if ($script:CmaOnWindows) {
        $rel = @{
            chrome   = 'Google\Chrome\Application\chrome.exe'
            brave    = 'BraveSoftware\Brave-Browser\Application\brave.exe'
            edge     = 'Microsoft\Edge\Application\msedge.exe'
            chromium = 'Chromium\Application\chrome.exe'
        }[$id]
        if (-not $rel) { return $null }
        foreach ($base in @($env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:LOCALAPPDATA)) {
            if ($base -and (Test-Path (Join-Path $base $rel))) { return (Join-Path $base $rel) }
        }
        return $null
    }
    $names = @{
        chrome = @('google-chrome', 'google-chrome-stable'); brave = @('brave-browser', 'brave', 'brave-browser-stable')
        edge = @('microsoft-edge', 'microsoft-edge-stable'); chromium = @('chromium', 'chromium-browser')
    }[$id]
    foreach ($n in $names) {
        $c = Get-Command $n -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($c) { return $c.Source }
    }
    return $null
}

function ccb {
    $want = if ($args.Count -gt 0) { "$($args[0])" } elseif ($env:CLAUDE_PROFILE) { $env:CLAUDE_PROFILE } else { _CmaLast }
    $p = _CmaResolve $want
    if (-not $p) { Write-Host "Profile '$want' not found."; return }
    $prof = _CmaGet $p
    if (-not $prof.Browser -or -not $prof.BrowserProfile) {
        Write-Host "Profile '$p' has no browser profile linked. Run the setup skill again to link one."
        return
    }
    $exe = _CmaBrowserExe $prof.Browser
    if (-not $exe) { Write-Host "Browser '$($prof.Browser)' not found."; return }
    Start-Process -FilePath $exe -ArgumentList "--profile-directory=`"$($prof.BrowserProfile)`" https://claude.ai/"
    Write-Host "Opened $($prof.Browser) (browser profile folder '$($prof.BrowserProfile)') for Claude profile '$p'."
}

function ccw {
    $rest = @($args)
    $p = $null
    if ($rest.Count -gt 0) { $p = _CmaResolve "$($rest[0])"; if ($p) { $rest = @($rest | Select-Object -Skip 1) } }
    if (-not $p) { $p = if ($env:CLAUDE_PROFILE) { $env:CLAUDE_PROFILE } else { _CmaSelect } }
    if (-not $p) { return }
    ccb $p
    Start-Sleep -Milliseconds 1500
    claude $p --chrome @rest
}

function ccn {
    $p = if ($args.Count -gt 0) { "$($args[0])" } else { '' }
    if (-not $script:CmaOnWindows) { Write-Host 'ccn opens a new window on Windows only; on Linux use the bash version.'; return }
    $vars = 'CLAUDE_CODE_CHILD_SESSION', 'CLAUDE_CODE_SESSION_ID', 'CLAUDE_CODE_ENTRYPOINT', 'CLAUDE_CODE_MESSAGING_SOCKET',
        'CLAUDE_CODE_MESSAGING_TOKEN', 'CLAUDE_PID', 'CLAUDECODE', 'CLAUDE_CONFIG_DIR'
    $runtime = Join-Path (Join-Path (_CmaRoot) '_bin') 'claude-profiles.ps1'
    $inner = "foreach (`$v in '$($vars -join "','")') { Remove-Item Env:`$v -ErrorAction SilentlyContinue }; . '$runtime'; claude $p"
    $shell = if (Get-Command pwsh -ErrorAction SilentlyContinue) { 'pwsh' } else { 'powershell' }
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($inner))
    if (Get-Command wt -ErrorAction SilentlyContinue) {
        Start-Process wt -ArgumentList "new-tab $shell -NoExit -EncodedCommand $enc"
    } else {
        Start-Process $shell -ArgumentList "-NoExit -EncodedCommand $enc"
    }
    Write-Host "  new clean window opened$(if ($p) { " for profile '$p'" })"
}

function new-claude-profile {
    if ($args.Count -lt 1) { Write-Host 'Usage: new-claude-profile <name> [chrome|brave|edge|chromium] [browser profile folder]'; return }
    $line = "$($args[0])|new|$(if ($args.Count -gt 1) { $args[1] })|$(if ($args.Count -gt 2) { $args[2] })"
    $seed = (@(_CmaProfiles) | Select-Object -First 1).Name
    $installer = Join-Path (Join-Path (_CmaRoot) '_bin') 'install.ps1'
    $shell = if ($PSVersionTable.PSEdition -eq 'Core') { (Get-Process -Id $PID).Path } else { 'powershell' }
    & $shell -NoProfile -ExecutionPolicy Bypass -File $installer -Add $line -SeedFrom $seed
}
