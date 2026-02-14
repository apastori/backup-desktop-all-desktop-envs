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

if not defined SZ (
    echo 7-Zip not found. Install 7-Zip to backup Desktop.
    exit /b 1
)

set "VOL_ARG=-v%VOLUME_MB%m"

REM Compress each subdirectory (exclude backups folder)
for /d %%D in ("%DESKTOP%\*") do (
    if /i "%%~nxD"=="backups" goto :continue_dir
    set "DIRNAME=%%~nxD"
    set "ARCHIVE=%DEST%\!DIRNAME!.7z"
    echo Compressing !DIRNAME!...
    "%SZ%" a -t7z !VOL_ARG! "!ARCHIVE!" "%%D" -xr!node_modules -xr!venv -xr!.venv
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
    "%SZ%" a -t7z !VOL_ARG! "%DEST%\files.7z" "!FILES_TEMP!"
)
if exist "!FILES_TEMP!" rmdir /s /q "!FILES_TEMP!" 2>nul

echo.
echo Backed up to %DEST%
exit /b 0
