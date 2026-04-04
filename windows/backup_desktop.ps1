# Snapshot backup: copies Desktop and Documents into one timestamped folder.
#
# Usage:
#   .\backup_desktop.ps1
#   .\backup_desktop.ps1 -BackupRoot "D:\backups" -Compress
#   .\backup_desktop.ps1 -RetentionDays 30 -RetentionCount 12
#
# Environment:
#   BACKUP_ROOT — default destination (overridden by -BackupRoot)
#   BACKUP_SOURCE_DESKTOP / BACKUP_SOURCE_DOCUMENTS — if set, use instead of known folders (tests / advanced)
#
# Run via backup_desktop_ps1.cmd if execution policy blocks scripts.
# -WhatIf: robocopy /L only; nothing is written.
# Runtime help: -Help, -h, --help, /?, or -? (see Show-Usage).

[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string] $BackupRoot = "",
    [switch] $Compress,
    [int] $RetentionDays = 0,
    [int] $RetentionCount = 0,
    [Alias('h')]
    [switch] $Help,
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]] $RemainingArguments = @()
)

function Show-Usage {
    $me = Split-Path -Leaf $PSCommandPath
    [Console]::Error.WriteLine(
        "Usage: .\$me [-BackupRoot <path>] [-Compress] [-RetentionDays N] [-RetentionCount M] [-WhatIf] [-Help]"
    )
}

if ($Help) {
    Show-Usage
    exit 1
}

foreach ($a in $RemainingArguments) {
    if ($a -in @('--help', '/?', '-?')) {
        Show-Usage
        exit 1
    }
    [Console]::Error.WriteLine("Unknown option: $a")
    Show-Usage
    exit 1
}

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# Directory names excluded from copy (recursive): dev caches, backup output, VCS metadata.
$script:ExcludeDirs = @(
    "node_modules", "venv", ".venv", "backups", ".git",
    ".mypy_cache", ".pytest_cache", ".ruff_cache", "__pycache__"
)
# File patterns excluded (Windows shortcuts / internet shortcuts — not *.exe; see docs).
$script:ExcludeFileGlobs = @("*.lnk", "*.url")

function Test-RobocopySuccess {
    [CmdletBinding()]
    param([int] $ExitCode)
    # Robocopy: 0–7 = success (with different copy semantics); 8+ = failure.
    return ($ExitCode -ge 0 -and $ExitCode -lt 8)
}

function Get-ResolvedBackupRoot {
    $path = $null
    if ($BackupRoot -and $BackupRoot.Trim().Length -gt 0) {
        $path = $BackupRoot.Trim()
    }
    elseif ($env:BACKUP_ROOT -and $env:BACKUP_ROOT.Trim().Length -gt 0) {
        $path = $env:BACKUP_ROOT.Trim()
    }
    else {
        $desktop = [Environment]::GetFolderPath("Desktop")
        $path = Join-Path $desktop "backups"
    }
    if (-not (Test-Path -LiteralPath $path)) {
        [void][System.IO.Directory]::CreateDirectory($path)
    }
    return (Resolve-Path -LiteralPath $path).Path
}

function Get-SourceDirectoryPair {
    $desktop = $null
    $documents = $null
    $ds = $env:BACKUP_SOURCE_DESKTOP
    $doc = $env:BACKUP_SOURCE_DOCUMENTS
    if ($ds -and $ds.Trim().Length -gt 0) {
        $desktop = $ds.Trim()
    }
    else {
        $desktop = [Environment]::GetFolderPath("Desktop")
    }
    if ($doc -and $doc.Trim().Length -gt 0) {
        $documents = $doc.Trim()
    }
    else {
        $documents = [Environment]::GetFolderPath("MyDocuments")
    }
    return @{
        Desktop   = $desktop
        Documents = $documents
    }
}

function Get-RunFolderName {
    $ts = Get-Date -Format "yyyyMMdd-HHmmss"
    return "backup_$ts"
}

function Build-RobocopyExcludeArgs {
    $args = @("/XD")
    $args += $script:ExcludeDirs
    return $args
}

function Invoke-DesktopDocumentsBackup {
    [CmdletBinding()]
    param(
        [hashtable] $Sources,
        [string] $RunDir,
        [switch] $DryRun
    )

    $xdArgs = Build-RobocopyExcludeArgs
    # /XJ: skip junction points (Windows Documents often has localized junctions to Music/Pictures/Videos).
    $robocopyBase = @(
        "/E", "/COPY:DAT", "/XJ", "/R:2", "/W:2",
        "/NFL", "/NDL", "/NJH", "/NJS", "/NP"
    )
    if ($DryRun) {
        $robocopyBase += "/L"
    }

    $pairs = @(
        @{ Label = "Desktop"; Path = $Sources.Desktop },
        @{ Label = "Documents"; Path = $Sources.Documents }
    )

    foreach ($p in $pairs) {
        $label = $p.Label
        $src = $p.Path
        $dest = Join-Path $RunDir $label

        if (-not (Test-Path -LiteralPath $src)) {
            Write-Warning "Source not found, skipping ${label}: $src"
            continue
        }

        [void][System.IO.Directory]::CreateDirectory($dest)
        Write-Host "$(if ($DryRun) { 'WhatIf: listing' } else { 'Copying' }) $label..." -ForegroundColor Cyan

        $xfArgs = @("/XF") + $script:ExcludeFileGlobs
        $allArgs = @($src, $dest) + $robocopyBase + $xdArgs + $xfArgs
        & robocopy @allArgs
        $code = $LASTEXITCODE
        if (-not (Test-RobocopySuccess -ExitCode $code)) {
            if ($DryRun) {
                Write-Warning "robocopy /L exited with $code for $label (listing may still be useful; check output above)."
            }
            else {
                throw "robocopy failed for $label (exit $code)."
            }
        }
    }
}

function Compress-RunSubfolders {
    [CmdletBinding()]
    param([string] $RunDir)

    # Prefer tar (Windows 10+); creates .zip when extension is .zip.
    $tar = Get-Command tar -ErrorAction SilentlyContinue
    foreach ($name in @("Desktop", "Documents")) {
        $folder = Join-Path $RunDir $name
        if (-not (Test-Path -LiteralPath $folder)) {
            continue
        }
        $zipPath = Join-Path $RunDir "$name.zip"
        Write-Host "Compressing $name..." -ForegroundColor Yellow
        if ($tar) {
            Push-Location $RunDir
            try {
                & tar.exe -a -cf $zipPath $name
                if ($LASTEXITCODE -ne 0) {
                    throw "tar compression failed for $name (exit $LASTEXITCODE)."
                }
            }
            finally {
                Pop-Location
            }
        }
        else {
            Compress-Archive -Path $folder -DestinationPath $zipPath -Force
        }
        Remove-Item -LiteralPath $folder -Recurse -Force
    }
}

function Write-RunManifest {
    [CmdletBinding()]
    param(
        [string] $RunDir,
        [hashtable] $Sources,
        [string] $BackupRoot,
        [bool] $Compressed,
        [double] $DurationSec
    )

    $manifestPath = Join-Path $RunDir "manifest.json"
    $o = [ordered]@{
        schema      = "backup-desktop/1"
        completedUtc = (Get-Date).ToUniversalTime().ToString("o")
        hostname     = $env:COMPUTERNAME
        os           = [System.Environment]::OSVersion.VersionString
        backupRoot   = $BackupRoot
        runDir       = $RunDir
        sources      = @{
            Desktop   = $Sources.Desktop
            Documents = $Sources.Documents
        }
        excludes         = $script:ExcludeDirs
        excludeFileGlobs = $script:ExcludeFileGlobs
        compressed       = $Compressed
        durationSec  = [math]::Round($DurationSec, 3)
        psVersion    = $PSVersionTable.PSVersion.ToString()
    }
    $json = $o | ConvertTo-Json -Depth 5
    Set-Content -LiteralPath $manifestPath -Value $json -Encoding UTF8
    Write-Host "Wrote manifest: $manifestPath" -ForegroundColor Green
}

function Write-LogLine {
    [CmdletBinding()]
    param(
        [string] $BackupRoot,
        [string] $Message
    )

    $logDir = Join-Path $BackupRoot "logs"
    if (-not (Test-Path -LiteralPath $logDir)) {
        [void][System.IO.Directory]::CreateDirectory($logDir)
    }
    $logFile = Join-Path $logDir "backup.log"
    $line = "{0} {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Message
    Add-Content -LiteralPath $logFile -Value $line -Encoding UTF8
    Write-Host $line
}

function Invoke-RetentionPolicy {
    [CmdletBinding()]
    param(
        [string] $BackupRoot,
        [int] $RetentionDays,
        [int] $RetentionCount
    )

    if ($RetentionDays -le 0 -and $RetentionCount -le 0) {
        return
    }

    $runs = @(Get-ChildItem -LiteralPath $BackupRoot -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like "backup_*" } |
        Sort-Object CreationTimeUtc -Descending)

    if ($RetentionCount -gt 0 -and $runs.Count -gt $RetentionCount) {
        $toRemove = $runs | Select-Object -Skip $RetentionCount
        foreach ($d in $toRemove) {
            Remove-Item -LiteralPath $d.FullName -Recurse -Force
            Write-Host "Removed old backup (count): $($d.Name)" -ForegroundColor DarkYellow
        }
        $runs = @(Get-ChildItem -LiteralPath $BackupRoot -Directory -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -like "backup_*" } |
            Sort-Object CreationTimeUtc -Descending)
    }

    if ($RetentionDays -gt 0) {
        $cutoff = (Get-Date).AddDays(-$RetentionDays)
        foreach ($d in $runs) {
            if ($d.CreationTime -lt $cutoff) {
                Remove-Item -LiteralPath $d.FullName -Recurse -Force
                Write-Host "Removed old backup (age): $($d.Name)" -ForegroundColor DarkYellow
            }
        }
    }
}

function Main {
    if ($WhatIfPreference) {
        $sources = Get-SourceDirectoryPair
        Write-Host "WhatIf: robocopy /L only (list files that would be copied); no backup under BACKUP_ROOT." -ForegroundColor Cyan
        $dummy = Join-Path $env:TEMP ("backup-whatif-" + (Get-Date -Format "yyyyMMddHHmmss"))
        [void][System.IO.Directory]::CreateDirectory($dummy)
        try {
            Invoke-DesktopDocumentsBackup -Sources $sources -RunDir $dummy -DryRun
        }
        finally {
            Remove-Item -LiteralPath $dummy -Recurse -Force -ErrorAction SilentlyContinue -WhatIf:$false
        }
        return
    }

    $sources = Get-SourceDirectoryPair
    $root = Get-ResolvedBackupRoot

    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $runName = Get-RunFolderName
    $runDir = Join-Path $root $runName
    [void][System.IO.Directory]::CreateDirectory($runDir)

    try {
        Invoke-DesktopDocumentsBackup -Sources $sources -RunDir $runDir
        if ($Compress) {
            Compress-RunSubfolders -RunDir $runDir
        }
    }
    finally {
        $sw.Stop()
    }

    Write-RunManifest -RunDir $runDir -Sources $sources -BackupRoot $root -Compressed:$Compress -DurationSec $sw.Elapsed.TotalSeconds
    Write-LogLine -BackupRoot $root -Message "OK $runName$(if ($Compress) { ' (compressed)' })"

    Invoke-RetentionPolicy -BackupRoot $root -RetentionDays $RetentionDays -RetentionCount $RetentionCount

    Write-Host "Backup complete: $runDir" -ForegroundColor Green
}

Main
# Robocopy uses exit 1–7 for success variants; clear so callers see 0 on success.
exit 0
