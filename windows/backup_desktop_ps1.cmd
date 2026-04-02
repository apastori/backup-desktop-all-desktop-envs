@echo off
REM Runs backup_desktop.ps1 with ExecutionPolicy Bypass.
REM Use when PowerShell script execution is restricted.

set "SCRIPT_DIR=%~dp0"
set "PS1_PATH=%SCRIPT_DIR%backup_desktop.ps1"

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%PS1_PATH%" %*
exit /b %ERRORLEVEL%
