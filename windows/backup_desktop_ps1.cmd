@echo off
REM Runs backup-desktop.ps1 via PowerShell with ExecutionPolicy Bypass.
REM Use this when PowerShell script execution is restricted.

set "SCRIPT_DIR=%~dp0"
set "PS1_PATH=%SCRIPT_DIR%backup-desktop.ps1"

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%PS1_PATH%" %*
exit /b %ERRORLEVEL%
