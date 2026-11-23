# cma-entry.ps1 - entry point for the cmd.exe shims: cma-entry.ps1 <function> [args...]
. (Join-Path $PSScriptRoot 'claude-profiles.ps1')
$fn = $args[0]
$rest = @($args | Select-Object -Skip 1)
& $fn @rest
