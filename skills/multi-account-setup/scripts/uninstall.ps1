# uninstall.ps1 - remove the claude-multi-account block from the PowerShell profiles and
# the _bin entry from the user PATH. Keeps ~/claude-profiles (logins, history) and ~/.claude.
$ErrorActionPreference = 'Stop'
$onWindows = ($IsWindows -or $PSVersionTable.PSEdition -eq 'Desktop')
$Bin = Join-Path (Join-Path $HOME 'claude-profiles') '_bin'
$Utf8 = New-Object System.Text.UTF8Encoding($false)
if ($onWindows) {
    $docs = [Environment]::GetFolderPath('MyDocuments')
    $psProfiles = @((Join-Path $docs 'PowerShell\profile.ps1'), (Join-Path $docs 'WindowsPowerShell\profile.ps1'))
} else { $psProfiles = @((Join-Path $HOME '.config/powershell/profile.ps1')) }

$cleaned = @(); $backups = @(); $pathCleaned = $false
foreach ($pf in $psProfiles) {
    if (-not (Test-Path $pf)) { continue }
    $c = [IO.File]::ReadAllText($pf)
    if ($c -notmatch '(?m)^# BEGIN claude-multi-account') { continue }
    $bk = "$pf.bak-claude-multi-account-" + (Get-Date -Format 'yyyyMMddHHmmss')
    if (Test-Path $bk) { $bk += '-u' }
    Copy-Item $pf $bk; $backups += $bk
    $c = [regex]::Replace($c, '(?ms)^# BEGIN claude-multi-account\r?\n.*?^# END claude-multi-account\r?\n?', '')
    [IO.File]::WriteAllText($pf, $c, $Utf8)
    $cleaned += $pf
}
if ($onWindows) {
    $entries = @([Environment]::GetEnvironmentVariable('Path', 'User') -split ';' | Where-Object { $_ })
    $kept = @($entries | Where-Object { $_.TrimEnd('\') -ine $Bin.TrimEnd('\') })
    if ($kept.Count -ne $entries.Count) {
        [Environment]::SetEnvironmentVariable('Path', $kept -join ';', 'User')
        $pathCleaned = $true
    }
}
[ordered]@{ ok = $true; cleaned = @($cleaned); backups = @($backups); path_cleaned = $pathCleaned
    kept = @((Join-Path $HOME 'claude-profiles'), (Join-Path $HOME '.claude')) } | ConvertTo-Json -Compress
