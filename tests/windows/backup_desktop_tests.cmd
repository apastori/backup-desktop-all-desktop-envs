@echo off
REM Self-test for windows\backup_desktop.cmd only — pure cmd.exe (no PowerShell).
REM Builds fake Desktop/Documents + temp BACKUP_ROOT, calls backup_desktop.cmd, checks outputs, deletes temp.
REM Full suite (PS1 + launcher + retention) is backup_desktop_tests.ps1 or backup_desktop_tests_ps1.cmd.

setlocal enabledelayedexpansion

set "ERR=0"

pushd "%~dp0..\.." 2>nul
if errorlevel 1 (
    echo ERROR: cannot resolve repository root. >&2
    exit /b 1
)
set "REPO_ROOT=%CD%"
popd

set "BACKUP_CMD=%REPO_ROOT%\windows\backup_desktop.cmd"
if not exist "%BACKUP_CMD%" (
    echo ERROR: missing "%BACKUP_CMD%" >&2
    exit /b 1
)

set "BASE=%TEMP%\backup-cmdtest-%RANDOM%%RANDOM%"
set "FAKE=%BASE%\fakehome"
set "OUT=%BASE%\out"
set "OUTRET=%BASE%\retention_out"

mkdir "%FAKE%\Desktop" 2>nul
mkdir "%FAKE%\Documents" 2>nul
> "%FAKE%\Desktop\desktop_marker.txt" echo desktop-ok
> "%FAKE%\Documents\documents_marker.txt" echo documents-ok

echo [tests] Temp: %BASE%
echo [tests] 1/2 backup_desktop.cmd (copy + manifest.txt)

set "BACKUP_ROOT=%OUT%"
set "BACKUP_SOURCE_DESKTOP=%FAKE%\Desktop"
set "BACKUP_SOURCE_DOCUMENTS=%FAKE%\Documents"
set "BACKUP_RETENTION_COUNT="
set "BACKUP_COMPRESS="
set "BACKUP_DRY_RUN="

call "%BACKUP_CMD%"
if errorlevel 1 set "ERR=1"
if "!ERR!"=="1" (
    echo ERROR: backup_desktop.cmd exited with error. >&2
    call :Cleanup
    exit /b 1
)

set "RUNDIR="
for /f "delims=" %%D in ('dir /b /ad "%OUT%\backup_*" 2^>nul') do set "RUNDIR=%OUT%\%%D"
if not defined RUNDIR (
    echo ERROR: no backup_* folder under "%OUT%". >&2
    call :Cleanup
    exit /b 1
)

if not exist "%RUNDIR%\manifest.txt" (
    echo ERROR: missing manifest.txt in "%RUNDIR%". >&2
    call :Cleanup
    exit /b 1
)
if not exist "%RUNDIR%\Desktop\desktop_marker.txt" (
    echo ERROR: missing Desktop\desktop_marker.txt. >&2
    call :Cleanup
    exit /b 1
)
if not exist "%RUNDIR%\Documents\documents_marker.txt" (
    echo ERROR: missing Documents\documents_marker.txt. >&2
    call :Cleanup
    exit /b 1
)

echo [tests] 2/2 BACKUP_RETENTION_COUNT=1 (two runs, expect one backup_* folder)

mkdir "%OUTRET%" 2>nul
set "BACKUP_ROOT=%OUTRET%"
set "BACKUP_RETENTION_COUNT=1"

call "%BACKUP_CMD%"
if errorlevel 1 (
    echo ERROR: retention run 1 failed. >&2
    call :Cleanup
    exit /b 1
)

REM ~2s delay (works when stdin is not a console; timeout /t often fails there)
ping 127.0.0.1 -n 3 >nul

call "%BACKUP_CMD%"
if errorlevel 1 (
    echo ERROR: retention run 2 failed. >&2
    call :Cleanup
    exit /b 1
)

set /a CNT=0
for /f "delims=" %%D in ('dir /b /ad "%OUTRET%\backup_*" 2^>nul') do set /a CNT+=1

if not "!CNT!"=="1" (
    echo ERROR: expected 1 backup_* in retention folder, got !CNT!. >&2
    call :Cleanup
    exit /b 1
)

echo [tests] All cmd self-tests passed.
call :Cleanup
exit /b 0

:Cleanup
if exist "%BASE%" rd /s /q "%BASE%" 2>nul
goto :EOF
