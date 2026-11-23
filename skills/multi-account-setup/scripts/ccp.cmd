@echo off
rem ccp.cmd - pin a Claude profile in this cmd window (a child process cannot change cmd's environment).
if "%~1"=="" (
  echo Usage: ccp ^<profile^>
  exit /b 1
)
set "CLAUDE_PROFILE=%~1"
echo   profile pinned in this window: %~1
