# Backup tool self-tests

These tests use **isolated temp directories** (fake Desktop/Documents + dedicated backup roots), then **delete** the temp tree when finished. The production scripts honor optional environment variables **`BACKUP_SOURCE_DESKTOP`** and **`BACKUP_SOURCE_DOCUMENTS`** so tests never read your real Desktop/Documents.

## Windows

### Pure `cmd` (no PowerShell)

Runs **`windows\backup_desktop.cmd`** only: fake sources, `manifest.txt`, marker files, then retention (`BACKUP_RETENTION_COUNT=1`, two runs, `ping`-based delay so folder names differ).

```cmd
tests\windows\backup_desktop_tests.cmd
```

### Full suite (PowerShell)

Requires **PowerShell** 5.1+ or **pwsh**. Exercises **`backup_desktop.ps1`**, **`backup_desktop.cmd`**, **`backup_desktop_ps1.cmd`**, and retention.

```cmd
tests\windows\backup_desktop_tests_ps1.cmd
```

Or:

```powershell
pwsh -File .\tests\windows\backup_desktop_tests.ps1
```

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\windows\backup_desktop_tests.ps1
```

What the **PowerShell** runner does:

1. **`windows\backup_desktop.ps1`** — `out_ps1\`; asserts `manifest.json` and markers.
2. **`windows\backup_desktop.cmd`** — `out_cmd\`; asserts `manifest.txt` (invoked via `cmd.exe /d /s /c "call \"…\backup_desktop.cmd\""` for UTF-8 BOM batch files).
3. **`windows\backup_desktop_ps1.cmd`** — `out_launcher\`.
4. **Retention** — two `.ps1` runs into `retention_out\` with `-RetentionCount 1` and a short sleep between runs.

Temp pattern: `%TEMP%\backup-cmdtest-*` (cmd-only) or `%TEMP%\backup-tool-selftest-<guid>\` (PowerShell; removed in `finally`).

## Unix (Linux / macOS / Git Bash)

Run from the **repository root**:

```bash
chmod +x tests/unix/backup_desktop_tests.sh
./tests/unix/backup_desktop_tests.sh
```

Requires **`bash`** and a copy tool chain (**`rsync`**, or **`tar`**, or **`find`** + **`cp`**—see `unix/backup_desktop.sh`). What runs:

1. **`unix/backup_desktop.sh`** — checks `manifest.json` and marker files under the latest `backup_*` run.
2. **Retention** — two runs with `--retention-count 1`; asserts one `backup_*` folder.

Temp directory: `mktemp` under `<repo>/.tmp_backup_selftest/` (not `/tmp`, so Git Bash + native `rsync` agree on paths; removed on exit via `trap`).

## Exit codes

- **0** — all checks passed.
- **1** — assertion failure or script error.

## Not covered here

- **`--compress`** / `BACKUP_COMPRESS` (optional manual check).
- **`-WhatIf`** on PowerShell (no writes under `BACKUP_ROOT`; quick manual run if needed).
