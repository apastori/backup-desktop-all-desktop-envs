# Self-test: fake Desktop/Documents + temp BACKUP_ROOT; exercises PS1, CMD launcher, CMD batch, retention.
# Deletes the temp tree in a finally block. Run: tests\windows\backup_desktop_tests.cmd or pwsh -File tests\windows\backup_desktop_tests.ps1

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

$RepoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$WindowsDir = Join-Path $RepoRoot "windows"
$Ps1 = Join-Path $WindowsDir "backup_desktop.ps1"
$CmdBat = Join-Path $WindowsDir "backup_desktop.cmd"
$Ps1Launcher = Join-Path $WindowsDir "backup_desktop_ps1.cmd"

$TempBase = Join-Path $env:TEMP ("backup-tool-selftest-" + [Guid]::NewGuid().ToString("N"))

function Write-TestLog {
    param([string] $Message)
    Write-Host "[tests] $Message" -ForegroundColor Cyan
}

function Assert-FileExists {
    param([string] $Path, [string] $Label)
    if (-not (Test-Path -LiteralPath $Path)) {
        throw "Assertion failed ($Label): missing $Path"
    }
}

function New-FakeUserFolders {
    param([string] $Base)

    $d = Join-Path $Base "fakehome\Desktop"
    $doc = Join-Path $Base "fakehome\Documents"
    New-Item -ItemType Directory -Force -Path $d, $doc | Out-Null
    Set-Content -LiteralPath (Join-Path $d "desktop_marker.txt") -Value "desktop-ok" -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $doc "documents_marker.txt") -Value "documents-ok" -Encoding UTF8
    return @{ Desktop = $d; Documents = $doc }
}

function Test-BackupRunLayout {
    param(
        [string] $BackupRoot,
        [string] $ExpectManifest,
        [string] $Label
    )

    $runs = @(Get-ChildItem -LiteralPath $BackupRoot -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like "backup_*" } |
        Sort-Object Name)
    if ($runs.Count -lt 1) {
        throw "Assertion failed ($Label): no backup_* folder under $BackupRoot"
    }
    $run = $runs[-1].FullName
    Assert-FileExists (Join-Path $run $ExpectManifest) "manifest ($Label)"
    Assert-FileExists (Join-Path $run "Desktop\desktop_marker.txt") "Desktop copy ($Label)"
    Assert-FileExists (Join-Path $run "Documents\documents_marker.txt") "Documents copy ($Label)"
}

try {
    Write-TestLog "Temp root: $TempBase"
    New-Item -ItemType Directory -Force -Path $TempBase | Out-Null

    $fake = New-FakeUserFolders -Base $TempBase

    $env:BACKUP_SOURCE_DESKTOP = $fake.Desktop
    $env:BACKUP_SOURCE_DOCUMENTS = $fake.Documents

    $outPs1 = Join-Path $TempBase "out_ps1"
    $outCmd = Join-Path $TempBase "out_cmd"
    $outLaunch = Join-Path $TempBase "out_launcher"
    New-Item -ItemType Directory -Force -Path $outPs1, $outCmd, $outLaunch | Out-Null

    Write-TestLog "1/4 backup_desktop.ps1 (full backup)"
    $env:BACKUP_ROOT = $outPs1
    & $Ps1 -BackupRoot $outPs1 -RetentionCount 0
    if ($LASTEXITCODE -ne 0) { throw "backup_desktop.ps1 exited $LASTEXITCODE" }
    Test-BackupRunLayout -BackupRoot $outPs1 -ExpectManifest "manifest.json" -Label "ps1"

    Write-TestLog "2/4 backup_desktop.cmd (robocopy only; invoke via cmd.exe /c for UTF-8 BOM)"
    $env:BACKUP_ROOT = $outCmd
    & cmd.exe /d /s /c "call `"$CmdBat`""
    if ($LASTEXITCODE -ne 0) { throw "backup_desktop.cmd exited $LASTEXITCODE" }
    Test-BackupRunLayout -BackupRoot $outCmd -ExpectManifest "manifest.txt" -Label "cmd"

    Write-TestLog "3/4 backup_desktop_ps1.cmd (launcher)"
    $env:BACKUP_ROOT = $outLaunch
    & $Ps1Launcher -BackupRoot $outLaunch -RetentionCount 0
    if ($LASTEXITCODE -ne 0) { throw "backup_desktop_ps1.cmd exited $LASTEXITCODE" }
    Test-BackupRunLayout -BackupRoot $outLaunch -ExpectManifest "manifest.json" -Label "launcher"
    $launchCount = (Get-ChildItem -LiteralPath $outLaunch -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -like "backup_*" } | Measure-Object).Count
    if ($launchCount -ne 1) {
        throw "Expected 1 backup_* in out_launcher, got $launchCount"
    }

    Write-TestLog "4/4 RetentionCount=1 (two runs, one folder remains)"
    $retRoot = Join-Path $TempBase "retention_out"
    New-Item -ItemType Directory -Force -Path $retRoot | Out-Null
    $env:BACKUP_ROOT = $retRoot
    & $Ps1 -BackupRoot $retRoot -RetentionCount 1
    if ($LASTEXITCODE -ne 0) { throw "retention run 1 failed" }
    Start-Sleep -Seconds 2
    & $Ps1 -BackupRoot $retRoot -RetentionCount 1
    if ($LASTEXITCODE -ne 0) { throw "retention run 2 failed" }
    $retentionLeft = (Get-ChildItem -LiteralPath $retRoot -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -like "backup_*" } | Measure-Object).Count
    if ($retentionLeft -ne 1) {
        throw "RetentionCount=1: expected 1 backup_* folder, got $retentionLeft"
    }

    Write-TestLog "All Windows self-tests passed."
}
catch {
    Write-Error $_
    exit 1
}
finally {
    if (Test-Path -LiteralPath $TempBase) {
        Write-TestLog "Removing temp: $TempBase"
        Remove-Item -LiteralPath $TempBase -Recurse -Force -ErrorAction SilentlyContinue
    }
    Remove-Item Env:\BACKUP_ROOT -ErrorAction SilentlyContinue
    Remove-Item Env:\BACKUP_SOURCE_DESKTOP -ErrorAction SilentlyContinue
    Remove-Item Env:\BACKUP_SOURCE_DOCUMENTS -ErrorAction SilentlyContinue
}

exit 0
