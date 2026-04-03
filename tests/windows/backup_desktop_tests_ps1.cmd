@echo off
REM Runs backup_desktop_tests.ps1 with ExecutionPolicy Bypass.
REM Double-click or run: tests\windows\backup_desktop_tests_ps1.cmd (full PowerShell suite)

set "SCRIPT_DIR=%~dp0"
set "PS1_PATH=%SCRIPT_DIR%backup_desktop_tests.ps1"

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%PS1_PATH%" %*
exit /b %ERRORLEVEL%
