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

$cleaned = @(); $backups = @(); $pathCleaned = $false
foreach ($pf in $psProfiles) {
    if (-not (Test-Path $pf)) { continue }
    $r = Read-Text $pf; $c = $r.Text
    if ($c -notmatch '(?m)^# BEGIN claude-multi-account') { continue }
    if ([regex]::Matches($c, '(?m)^# BEGIN claude-multi-account').Count -ne [regex]::Matches($c, '(?m)^# END claude-multi-account').Count) {
        [ordered]@{ ok = $false; error = "$pf has a BEGIN line without its matching END; fix it by hand first" } | ConvertTo-Json -Compress
        exit 1
    }
    $bk = "$pf.bak-claude-multi-account-" + (Get-Date -Format 'yyyyMMddHHmmss')
    if (Test-Path $bk) { $bk += '-u' }
    Copy-Item $pf $bk; $backups += $bk
    $c = [regex]::Replace($c, '(?ms)^# BEGIN claude-multi-account\r?\n.*?^# END claude-multi-account\r?\n?', '')
    [IO.File]::WriteAllText($pf, $c, $r.Encoding)
    $cleaned += $pf
}
if ($onWindows) {
    # raw registry value, so %VAR% entries stay %VAR%
    $k = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
    try {
        $raw = [string]$k.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        $entries = @($raw -split ';' | Where-Object { $_ })
        $kept = @($entries | Where-Object { [Environment]::ExpandEnvironmentVariables($_).TrimEnd('\') -ine $Bin.TrimEnd('\') })
        if ($kept.Count -ne $entries.Count) {
            $k.SetValue('Path', ($kept -join ';'), [Microsoft.Win32.RegistryValueKind]::ExpandString)
            $pathCleaned = $true
        }
    } finally { $k.Close() }
    if ($pathCleaned) {
        [Environment]::SetEnvironmentVariable('CMA_PATH_REFRESH', '1', 'User')
        [Environment]::SetEnvironmentVariable('CMA_PATH_REFRESH', $null, 'User')
    }
}
[ordered]@{ ok = $true; cleaned = @($cleaned); backups = @($backups); path_cleaned = $pathCleaned
    kept = @((Join-Path $HOME 'claude-profiles'), (Join-Path $HOME '.claude')) } | ConvertTo-Json -Compress
