# Tests for the PowerShell side, run with pwsh (works on Linux too):
#   pwsh -NoProfile -File tests/test_windows_side.ps1
# Windows-only branches (user PATH, execution policy, cmd shims, junctions, wt)
# are not reachable here.
$ErrorActionPreference = 'Stop'
$Repo = Split-Path -Parent $PSScriptRoot
$Scripts = Join-Path $Repo 'skills/multi-account-setup/scripts'
$Pwsh = (Get-Process -Id $PID).Path
$script:pass = 0; $script:fail = 0

function Check($desc, $expected, $actual) {
    if ("$actual".Contains("$expected")) { $script:pass++ }
    else { $script:fail++; Write-Host "FAIL: $desc`n  expected to contain: $expected`n  got: $actual" }
}
function CheckNot($desc, $unexpected, $actual) {
    if ("$actual".Contains("$unexpected")) { $script:fail++; Write-Host "FAIL: $desc`n  should not contain: $unexpected`n  got: $actual" }
    else { $script:pass++ }
}

function New-FakeHome {
    $h = Join-Path ([IO.Path]::GetTempPath()) ("cma-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force -Path "$h/fakebin", "$h/claude-profiles" | Out-Null
    Set-Content "$h/fakebin/claude" "#!/bin/sh`necho `"DIR=`${CLAUDE_CONFIG_DIR-unset} ARGS=`$*`"" -NoNewline
    foreach ($b in 'brave-browser', 'google-chrome') {
        Set-Content "$h/fakebin/$b" "#!/bin/sh`nfor a in `"`$@`"; do printf '%s\n' `"`$a`"; done > `"`$HOME/browser-args`"" -NoNewline
    }
    chmod +x "$h/fakebin/claude" "$h/fakebin/brave-browser" "$h/fakebin/google-chrome"
    return $h
}

# Run a command in a child pwsh with a fake HOME and redirected stdin (no console input).
function Invoke-In($h, [string]$cmd, [hashtable]$extraEnv = @{}) {
    $saved = @{ HOME = $env:HOME; PATH = $env:PATH; CLAUDE_CONFIG_DIR = $env:CLAUDE_CONFIG_DIR; CLAUDE_PROFILE = $env:CLAUDE_PROFILE }
    try {
        $env:HOME = $h; $env:PATH = "$h/fakebin:/usr/bin:/bin"
        Remove-Item Env:CLAUDE_CONFIG_DIR, Env:CLAUDE_PROFILE -ErrorAction SilentlyContinue
        foreach ($k in $extraEnv.Keys) { Set-Item "Env:$k" $extraEnv[$k] }
        $full = ". '$Scripts/claude-profiles.ps1'; $cmd"
        return ('' | & $Pwsh -NoProfile -NonInteractive -Command $full 2>&1 | Out-String)
    } finally {
        foreach ($k in $saved.Keys) { if ($null -eq $saved[$k]) { Remove-Item "Env:$k" -ErrorAction SilentlyContinue } else { Set-Item "Env:$k" $saved[$k] } }
        foreach ($k in $extraEnv.Keys) { if (-not $saved.ContainsKey($k)) { Remove-Item "Env:$k" -ErrorAction SilentlyContinue } }
    }
}

function Invoke-Script($h, [string]$script, [string[]]$scriptArgs) {
    $savedHome = $env:HOME; $savedPath = $env:PATH
    try {
        $env:HOME = $h; $env:PATH = "$h/fakebin:/usr/bin:/bin"
        return ('' | & $Pwsh -NoProfile -NonInteractive -File (Join-Path $Scripts $script) @scriptArgs 2>&1 | Out-String)
    } finally { $env:HOME = $savedHome; $env:PATH = $savedPath }
}

# ---------------------------------------------------------------- runtime
$h = New-FakeHome
@"
# name|config_dir|browser|browser_profile_dir
pessoal|default|brave|Default
trabalho|~/claude-profiles/trabalho|brave|Profile 1
semnav|~/claude-profiles/semnav||
"@ | Set-Content "$h/claude-profiles/profiles.conf"
New-Item -ItemType Directory -Force "$h/claude-profiles/trabalho", "$h/.claude" | Out-Null
$W = "$h/claude-profiles/trabalho"

Check 'name selects dir' "DIR=$W ARGS=-p oi" (Invoke-In $h 'claude trabalho -p oi')
Check 'default unsets CLAUDE_CONFIG_DIR' 'DIR=unset ARGS=x' (Invoke-In $h 'claude 1 x' @{ CLAUDE_CONFIG_DIR = '/elsewhere' })
Check '-s expands' 'ARGS=--dangerously-skip-permissions' (Invoke-In $h 'claude trabalho -s')
Check 'unknown word is an argument (passthrough)' 'ARGS=naoexiste' (Invoke-In $h 'claude naoexiste')
'trabalho' | Set-Content "$h/claude-profiles/.last-profile"
Check 'non-interactive, no profile: passthrough with env untouched' 'DIR=unset ARGS=mcp list' (Invoke-In $h 'claude mcp list')
Check 'ccp pins profile' "DIR=$W ARGS=" (Invoke-In $h 'ccp trabalho | Out-Null; claude')
Check 'env restored after claude' 'AFTER=none' (Invoke-In $h 'claude trabalho | Out-Null; "AFTER=$(if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { ''none'' })"')

'{"oauthAccount": {"emailAddress": "home@x.com"}}' | Set-Content "$h/.claude.json"
'{}' | Set-Content "$h/.claude/.credentials.json"
"{`n  `"oauthAccount`": {`n    `"emailAddress`": `"work@x.com`"`n  }`n}" | Set-Content "$W/.claude.json"
'{}' | Set-Content "$W/.credentials.json"
$out = Invoke-In $h 'ccl'
Check 'ccl default email' 'home@x.com' $out
Check 'ccl work email' 'work@x.com' $out
Check 'ccl not logged in' '(not logged in)' $out

$out = Invoke-In $h 'ccb trabalho; Start-Sleep -Milliseconds 800; Get-Content "$HOME/browser-args"'
Check 'ccb keeps profile dir with space intact' '--profile-directory=Profile 1' $out
Check 'ccb opens claude.ai' 'https://claude.ai/' $out
Check '-- survives the PowerShell function' 'ARGS=mcp add x -- npx -y pkg' (Invoke-In $h 'claude trabalho mcp add x -- npx -y pkg')
Check '-s after a subcommand is left alone' 'ARGS=mcp add -s user x' (Invoke-In $h 'claude trabalho mcp add -s user x')
Check '-s after -- is left alone' 'ARGS=-p x -- -s' (Invoke-In $h 'claude trabalho -p x -- -s')
Check 'ccb without browser fails' 'no browser profile linked' (Invoke-In $h 'ccb semnav')

# ---------------------------------------------------------------- detect
$d = New-FakeHome
Remove-Item "$d/claude-profiles" -Recurse
New-Item -ItemType Directory -Force "$d/.config/BraveSoftware/Brave-Browser", "$d/.claude" | Out-Null
'{"profile":{"info_cache":{"Default":{"name":"Francisco"},"Profile 1":{"name":"Work"}}}}' | Set-Content "$d/.config/BraveSoftware/Brave-Browser/Local State"
'{"oauthAccount": {"emailAddress": "home@x.com"}}' | Set-Content "$d/.claude.json"
'{}' | Set-Content "$d/.claude/.credentials.json"
$j = Invoke-Script $d 'detect.ps1' @() | ConvertFrom-Json
Check 'detect install none' 'none' $j.install_state
Check 'detect default email' 'home@x.com' $j.default_email
Check 'detect brave profile' 'Work' (($j.browsers | Where-Object id -eq 'brave').profiles | Where-Object dir -eq 'Profile 1').name
Check 'detect shell' 'powershell' $j.shell

# ---------------------------------------------------------------- install
$i = New-FakeHome
Remove-Item "$i/claude-profiles" -Recurse
New-Item -ItemType Directory -Force "$i/.claude/skills/s", "$i/.claude/projects/p" | Out-Null
"{`"statusLine`": {`"command`": `"node $i/.claude/statusline.mjs`"}, `"x`": `"$i/.claude.json`"}" | Set-Content "$i/.claude/settings.json"
'skill' | Set-Content "$i/.claude/skills/s/SKILL.md"
'secret' | Set-Content "$i/.claude/.credentials.json"
$profilesArg = 'pessoal|default|brave|Default;trabalho|new|brave|Profile 1'
$out = Invoke-Script $i 'install.ps1' @('-Profiles', $profilesArg, '-SeedFrom', 'pessoal')
Check 'install ok' '"ok":true' $out
$conf = Get-Content "$i/claude-profiles/profiles.conf" -Raw
Check 'conf new line' 'trabalho|~/claude-profiles/trabalho|brave|Profile 1' $conf
$IW = "$i/claude-profiles/trabalho"
Check 'settings rewritten' "node $IW/statusline.mjs" (Get-Content "$IW/settings.json" -Raw)
Check '.claude.json neighbour untouched' "$i/.claude.json" (Get-Content "$IW/settings.json" -Raw)
Check 'skill seeded' 'skill' (Get-Content "$IW/skills/s/SKILL.md" -Raw)
Check 'no credentials copied' 'absent' $(if (Test-Path "$IW/.credentials.json") { 'present' } else { 'absent' })
Check 'runtime copied' 'yes' $(if ((Test-Path "$i/claude-profiles/_bin/claude-profiles.ps1") -and (Test-Path "$i/claude-profiles/_bin/cma-entry.ps1")) { 'yes' } else { 'no' })
$psprof = "$i/.config/powershell/profile.ps1"
$out = Invoke-Script $i 'install.ps1' @('-Profiles', $profilesArg, '-SeedFrom', 'pessoal')
Check 'rerun ok' '"ok":true' $out
Check 'one block after rerun' '1' ((Select-String -Path $psprof -Pattern '# BEGIN claude-multi-account').Count)
Check 'rerun same conf' $conf (Get-Content "$i/claude-profiles/profiles.conf" -Raw)
Check 'reserved name rejected' '"ok":false' (Invoke-Script $i 'install.ps1' @('-Profiles', 'mcp|new||'))
Check 'duplicate browser profile rejected' '"ok":false' (Invoke-Script $i 'install.ps1' @('-Profiles', 'a|default|brave|Default;b|new|brave|Default'))
Check 'add ok' '"ok":true' (Invoke-Script $i 'install.ps1' @('-Add', 'extra|new||'))
Check 'add line' 'extra|~/claude-profiles/extra||' (Get-Content "$i/claude-profiles/profiles.conf" -Raw)
Check 'remove ok' '"ok":true' (Invoke-Script $i 'install.ps1' @('-Remove', 'extra'))
CheckNot 'remove drops line' 'extra|' (Get-Content "$i/claude-profiles/profiles.conf" -Raw)

# rename a profile registered with an absolute path
Invoke-Script $i 'install.ps1' @('-Add', "abs|$i/claude-profiles/abs||") | Out-Null
'marker' | Set-Content "$i/claude-profiles/abs/marker"
$out = Invoke-Script $i 'install.ps1' @('-Rename', 'abs=novo')
Check 'rename abs ok' '"ok":true' $out
Check 'rename abs updates line' 'novo|~/claude-profiles/novo||' (Get-Content "$i/claude-profiles/profiles.conf" -Raw)
Check 'rename abs keeps data' 'marker' (Get-Content "$i/claude-profiles/novo/marker" -Raw)
Check 'rename abs no recreated folder' 'absent' $(if (Test-Path "$i/claude-profiles/abs") { 'present' } else { 'absent' })
Invoke-Script $i 'install.ps1' @('-Remove', 'novo') | Out-Null

# rename the shared-memory source: links follow it
$key = $i -replace '[^A-Za-z0-9]', '-'
Invoke-Script $i 'install.ps1' @('-Add', 'fonte|new||') | Out-Null
Invoke-Script $i 'install.ps1' @('-Add', 'leitor|new||', '-SharedMemory', 'fonte') | Out-Null
Invoke-Script $i 'install.ps1' @('-Rename', 'fonte=origem') | Out-Null
Check 'relinked after source rename' "$i/claude-profiles/origem/projects/$key/memory" ((Get-Item "$i/claude-profiles/leitor/projects/$key/memory" -Force).Target)
Invoke-Script $i 'install.ps1' @('-Remove', 'leitor') | Out-Null
Invoke-Script $i 'install.ps1' @('-Remove', 'origem') | Out-Null

# a UTF-16 profile with non-ASCII text keeps its encoding
$u = New-FakeHome
Remove-Item "$u/claude-profiles" -Recurse
New-Item -ItemType Directory -Force "$u/.config/powershell" | Out-Null
[IO.File]::WriteAllText("$u/.config/powershell/profile.ps1", "# Jo$([char]0xE3)o`n", [Text.Encoding]::Unicode)
Invoke-Script $u 'install.ps1' @('-Profiles', 'a|default||') | Out-Null
$bytes = [IO.File]::ReadAllBytes("$u/.config/powershell/profile.ps1")
Check 'utf-16 BOM kept' 'FF-FE' ([BitConverter]::ToString($bytes, 0, 2))
Check 'utf-16 content kept' "Jo$([char]0xE3)o" ([IO.File]::ReadAllText("$u/.config/powershell/profile.ps1"))

# BEGIN without END: refuse instead of eating the file on the next run
$x = New-FakeHome
Remove-Item "$x/claude-profiles" -Recurse
New-Item -ItemType Directory -Force "$x/.config/powershell" | Out-Null
"# BEGIN claude-multi-account`nold`nimportant_after`n" | Set-Content "$x/.config/powershell/profile.ps1" -NoNewline
Check 'unterminated block refused' '"ok":false' (Invoke-Script $x 'install.ps1' @('-Profiles', 'a|default||'))
Check 'unterminated block untouched' 'important_after' (Get-Content "$x/.config/powershell/profile.ps1" -Raw)

# parity with install.sh: same inputs, byte-identical profiles.conf
$b = New-FakeHome
Remove-Item "$b/claude-profiles" -Recurse
New-Item -ItemType Directory -Force "$b/.claude" | Out-Null
$savedHome = $env:HOME; $env:HOME = $b
bash (Join-Path $Scripts 'install.sh') --profile 'pessoal|default|brave|Default' --profile 'trabalho|new|brave|Profile 1' --shells bash | Out-Null
$env:HOME = $savedHome
Check 'conf parity with install.sh' 'same' $(if ((Get-Content "$b/claude-profiles/profiles.conf" -Raw) -ceq $conf) { 'same' } else { 'different' })

$out = Invoke-Script $i 'uninstall.ps1' @()
Check 'uninstall ok' '"ok":true' $out
Check 'block removed' '0' ((Select-String -Path $psprof -Pattern '# BEGIN claude-multi-account').Count)
Check 'profiles kept' 'yes' $(if (Test-Path "$i/claude-profiles/profiles.conf") { 'yes' } else { 'no' })

Write-Host "$($script:pass) passed, $($script:fail) failed"
exit $(if ($script:fail -eq 0) { 0 } else { 1 })
