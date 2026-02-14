# Backup Desktop folder. Always compresses; splits into volumes if very large.
# Run directly, or via backup-desktop.cmd if ExecutionPolicy blocks scripts

param(
    [int] $VolumeSizeMB = 500   # Split into N-MB volumes when compressing large backup
)

$ErrorActionPreference = "Stop"
$DesktopPath = [Environment]::GetFolderPath("Desktop")
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$BackupsRoot = Join-Path $DesktopPath "backups"
$Timestamp = Get-Date -Format "yyyyMMdd-HHmmss"

if (-not (Test-Path $DesktopPath)) {
    Write-Host "Desktop not found: $DesktopPath" -ForegroundColor Red
    exit 1
}

# Get Desktop size (MB)
$sizeBytes = (Get-ChildItem -Path $DesktopPath -Recurse -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
$sizeMB = [math]::Round($sizeBytes / 1MB, 2)
Write-Host "Desktop size: $sizeMB MB" -ForegroundColor Cyan

New-Item -ItemType Directory -Force -Path $BackupsRoot | Out-Null

# Find 7-Zip
$SevenZipPaths = @(
    "${env:ProgramFiles}\7-Zip\7z.exe",
    "${env:ProgramFiles(x86)}\7-Zip\7z.exe"
)
$SevenZip = $null
foreach ($p in $SevenZipPaths) {
    if (Test-Path $p) { $SevenZip = $p; break }
}
if (-not $SevenZip) { $SevenZip = (Get-Command 7z -ErrorAction SilentlyContinue).Source }

$archivePath = Join-Path $BackupsRoot "desktop-$Timestamp.7z"

if ($SevenZip) {
    # Compress with 7-Zip; exclude node_modules, venv, .venv
    Write-Host "Compressing with 7-Zip..." -ForegroundColor Yellow
    $excludeArgs = @("-xr!node_modules", "-xr!venv", "-xr!.venv", "-xr!backups")
    if ($sizeMB -gt ($VolumeSizeMB * 2)) {
        & $SevenZip a "-v${VolumeSizeMB}m" $archivePath $DesktopPath @excludeArgs
    } else {
        & $SevenZip a $archivePath $DesktopPath @excludeArgs
    }
    if ($LASTEXITCODE -eq 0) {
        $created = Get-ChildItem $BackupsRoot -Filter "desktop-$Timestamp*"
        Write-Host "Backed up (compressed):" -ForegroundColor Green
        $created | ForEach-Object { Write-Host "  - $($_.Name)" }
        exit 0
    }
}

# Fallback: robocopy (exclude) + Compress-Archive
Write-Host "7-Zip failed or not found. Trying robocopy + Compress-Archive..." -ForegroundColor Yellow
$zipPath = Join-Path $BackupsRoot "desktop-$Timestamp.zip"
$tempDir = Join-Path $env:TEMP "desktop-backup-$Timestamp"
try {
    New-Item -ItemType Directory -Force -Path $tempDir | Out-Null
    $null = robocopy $DesktopPath $tempDir /E /XD node_modules venv .venv backups /NFL /NDL /NJH /NJS
    if (Test-Path "$tempDir\*") {
        Compress-Archive -Path "$tempDir\*" -DestinationPath $zipPath -Force
        Write-Host "Backed up to $zipPath" -ForegroundColor Green
    }
} catch {
    Write-Host "Compression failed: $_" -ForegroundColor Red
} finally {
    if (Test-Path $tempDir) { Remove-Item $tempDir -Recurse -Force -ErrorAction SilentlyContinue }
}
if (Test-Path $zipPath) { exit 0 }
Write-Host "Compression failed. 7-Zip recommended." -ForegroundColor Red
exit 1
