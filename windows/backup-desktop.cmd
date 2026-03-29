@echo off
setlocal enabledelayedexpansion
REM Compress each Desktop subdirectory separately + top-level files.
REM Splits into 500MB volumes when an archive would be too large.

set "DESKTOP=%USERPROFILE%\Desktop"
set "SCRIPT_DIR=%~dp0"
set "BACKUPS=%DESKTOP%\backups"
set "VOLUME_MB=500"

for /f "delims=" %%a in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd-HHmmss"') do set "TIMESTAMP=%%a"

if not exist "%DESKTOP%" (
    echo Desktop not found: %DESKTOP%
    exit /b 1
)

if not exist "%BACKUPS%" mkdir "%BACKUPS%"
set "DEST=%BACKUPS%\desktop-%TIMESTAMP%"
mkdir "%DEST%"

set "SZ="
if exist "C:\Program Files\7-Zip\7z.exe" set "SZ=C:\Program Files\7-Zip\7z.exe"
if exist "C:\Program Files (x86)\7-Zip\7z.exe" if "!SZ!"=="" set "SZ=C:\Program Files (x86)\7-Zip\7z.exe"

set "VOL_ARG=-v%VOLUME_MB%m"

REM Native (tar) first; 7-Zip if not available
for /d %%D in ("%DESKTOP%\*") do (
    if /i "%%~nxD"=="backups" goto :continue_dir
    set "DIRNAME=%%~nxD"
    set "ARCHIVE_ZIP=%DEST%\!DIRNAME!.zip"
    set "ARCHIVE_7Z=%DEST%\!DIRNAME!.7z"
    echo Compressing !DIRNAME!...
    tar -a -cf "!ARCHIVE_ZIP!" --exclude=node_modules --exclude=venv --exclude=.venv "%%D" 2>nul
    if !ERRORLEVEL! neq 0 (
        if defined SZ (
            "%SZ%" a -t7z !VOL_ARG! "!ARCHIVE_7Z!" "%%D" -xr!node_modules -xr!venv -xr!.venv
        ) else (
            echo Native tool failed, 7-Zip not found. Skipping !DIRNAME!.
        )
    )
    :continue_dir
)

REM Compress top-level files
set "FILES_TEMP=%TEMP%\desktop-files-%TIMESTAMP%"
mkdir "!FILES_TEMP!" 2>nul
set "HAS_FILES=0"
for %%F in ("%DESKTOP%\*") do (
    if not exist "%%F\" (
        copy "%%F" "!FILES_TEMP!\" >nul 2>&1
        set "HAS_FILES=1"
    )
)

if "!HAS_FILES!"=="1" (
    echo Compressing desktop files...
    tar -a -cf "%DEST%\files.zip" "!FILES_TEMP!" 2>nul
    if !ERRORLEVEL! neq 0 (
        if defined SZ (
            "%SZ%" a -t7z !VOL_ARG! "%DEST%\files.7z" "!FILES_TEMP!"
        )
    )
)
if exist "!FILES_TEMP!" rmdir /s /q "!FILES_TEMP!" 2>nul

echo.
echo Backed up to %DEST%
exit /b 0
