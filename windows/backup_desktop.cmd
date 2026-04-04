@echo off
REM Snapshot backup (Desktop + Documents) using robocopy only — no PowerShell.
REM For full features (JSON manifest, -WhatIf, retention days) use backup_desktop.ps1 via backup_desktop_ps1.cmd.
REM
REM Usage: backup_desktop.cmd [/h | /? | -h | --help]
REM Environment (optional):
REM   BACKUP_ROOT           — destination root (default: %%USERPROFILE%%\Desktop\backups)
REM   BACKUP_COMPRESS=1     — after copy, zip Desktop/Documents with tar.exe if available (Windows 10+)
REM   BACKUP_RETENTION_COUNT — keep newest N backup_* folders; delete older (0 = off)
REM   BACKUP_DRY_RUN=1      — robocopy /L only (list files that would be copied); run folder is still created
REM   BACKUP_SOURCE_DESKTOP / BACKUP_SOURCE_DOCUMENTS — if set, use instead of %%USERPROFILE%%\Desktop|Documents (tests)
REM
REM Excludes: dirs (recursive) + *.lnk *.url (shortcuts); robocopy /XJ skips junctions under Documents.

setlocal enabledelayedexpansion

set "EXITCODE=0"

REM Do not use "call :label /?" — CMD treats that as CALL /? (help). Parse args inline instead.
if "%~1"=="" goto :ParseArgsDone
if /i "%~1"=="/?" goto :UsageOnly
if /i "%~1"=="-?" goto :UsageOnly
if /i "%~1"=="/help" goto :UsageOnly
if /i "%~1"=="-h" goto :UsageOnly
if /i "%~1"=="/h" goto :UsageOnly
if /i "%~1"=="--help" goto :UsageOnly
echo Unknown option: %~1 >&2
call :Usage
exit /b 1

:UsageOnly
call :Usage
exit /b 1

:ParseArgsDone

REM Timestamp: wmic LocalDateTime is locale-independent (Vista+). Fallback: locale-dependent %%date%%/%%time%%.
set "TS="
for /f "tokens=2 delims==" %%a in ('wmic os get localdatetime /value 2^>nul') do set "DT=%%a"
if defined DT (
    set "TS=!DT:~0,8!-!DT:~8,6!"
) else (
    call :FallbackTimestamp
)

if not defined TS (
    echo ERROR: Could not build backup timestamp. >&2
    exit /b 1
)

set "RUN_FOLDER=backup_!TS!"
set "DESKTOP=%USERPROFILE%\Desktop"
set "DOCUMENTS=%USERPROFILE%\Documents"
if defined BACKUP_SOURCE_DESKTOP set "DESKTOP=!BACKUP_SOURCE_DESKTOP!"
if defined BACKUP_SOURCE_DOCUMENTS set "DOCUMENTS=!BACKUP_SOURCE_DOCUMENTS!"

if defined BACKUP_ROOT (
    set "ROOT=!BACKUP_ROOT!"
) else (
    set "ROOT=!DESKTOP!\backups"
)

if not exist "!ROOT!" mkdir "!ROOT!"
set "RUN=!ROOT!\!RUN_FOLDER!"

if not exist "!RUN!" mkdir "!RUN!"

call :RobocopyOne "!DESKTOP!" "!RUN!\Desktop" Desktop
if errorlevel 1 set "EXITCODE=1" & goto :Done

call :RobocopyOne "!DOCUMENTS!" "!RUN!\Documents" Documents
if errorlevel 1 set "EXITCODE=1" & goto :Done

if /i "!BACKUP_COMPRESS!"=="1" (
    call :CompressRun
    if errorlevel 1 set "EXITCODE=1" & goto :Done
)

call :WriteManifestTxt
call :AppendLog

if defined BACKUP_RETENTION_COUNT if not "!BACKUP_RETENTION_COUNT!"=="0" call :RetentionCount

if "!EXITCODE!"=="0" (
    echo Backup complete: !RUN!
) else (
    echo Backup finished with errors. >&2
)

goto :Done

:Usage
echo Usage: %~nx0 >&2
echo   No CLI flags except /? or --help. Set BACKUP_ROOT, BACKUP_COMPRESS=1, BACKUP_RETENTION_COUNT, BACKUP_DRY_RUN=1, BACKUP_SOURCE_* ^(see REM header^). >&2
exit /b 1

:FallbackTimestamp
set "TS=%date:~-4,4%%date:~-10,2%%date:~-7,2%-%time:~0,2%%time:~3,2%%time:~6,2%"
set "TS=!TS: =0!"
exit /b 0

:RobocopyOne
set "SRC=%~1"
set "DST=%~2"
set "LABEL=%~3"
if not exist "!SRC!" (
    echo Warning: source not found, skipping !LABEL!: !SRC! >&2
    exit /b 0
)
if not exist "!DST!" mkdir "!DST!"
set "EXTRA="
if /i "!BACKUP_DRY_RUN!"=="1" set "EXTRA=/L"
robocopy "!SRC!" "!DST!" /E /COPY:DAT /XJ /XD node_modules venv .venv backups .git .mypy_cache .pytest_cache .ruff_cache __pycache__ /XF *.lnk *.url /R:2 /W:2 /NFL /NDL /NJH /NJS /NP !EXTRA!
set "RC=!ERRORLEVEL!"
if !RC! GEQ 8 (
    echo robocopy failed for !LABEL! exit !RC! >&2
    exit /b 1
)
exit /b 0

:CompressRun
where tar >nul 2>&1
if errorlevel 1 (
    echo WARNING: BACKUP_COMPRESS=1 but tar.exe not found. Leaving folders uncompressed. >&2
    exit /b 0
)
pushd "!RUN!"
if exist "Desktop" (
    tar -a -cf "Desktop.zip" "Desktop"
    if errorlevel 1 (
        popd
        exit /b 1
    )
    rd /s /q "Desktop"
)
if exist "Documents" (
    tar -a -cf "Documents.zip" "Documents"
    if errorlevel 1 (
        popd
        exit /b 1
    )
    rd /s /q "Documents"
)
popd
exit /b 0

:WriteManifestTxt
set "HOSTNAME=%COMPUTERNAME%"
for /f "delims=" %%h in ('hostname 2^>nul') do set "HOSTNAME=%%h"
set "MANIFEST=!RUN!\manifest.txt"
(
    echo schema=backup-desktop/1-cmd
    echo run=!RUN_FOLDER!
    echo completed_local=%date% %time%
    echo hostname=!HOSTNAME!
    echo backup_root=!ROOT!
    echo run_dir=!RUN!
    echo desktop_src=!DESKTOP!
    echo documents_src=!DOCUMENTS!
    if /i "!BACKUP_COMPRESS!"=="1" (echo compressed=1) else (echo compressed=0)
) > "!MANIFEST!"
echo Wrote manifest: !MANIFEST!
exit /b 0

:AppendLog
if not exist "!ROOT!\logs" mkdir "!ROOT!\logs"
echo %date% %time% OK !RUN_FOLDER!>> "!ROOT!\logs\backup.log"
exit /b 0

:RetentionCount
set /a RCOUNT=0 2>nul
set /a RCOUNT=!BACKUP_RETENTION_COUNT! 2>nul
if "!RCOUNT!"=="0" exit /b 0
set "IDX=0"
for /f "delims=" %%D in ('dir /b /ad /o-n "!ROOT!\backup_*" 2^>nul') do (
    set /a IDX+=1
    if !IDX! gtr !RCOUNT! (
        echo Removed old backup ^(count^): %%D
        rd /s /q "!ROOT!\%%D"
    )
)
exit /b 0

:Done
if not defined EXITCODE set "EXITCODE=0"
exit /b !EXITCODE!
