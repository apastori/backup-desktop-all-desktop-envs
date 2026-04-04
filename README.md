# Desktop & Documents snapshot backup

Cross-platform **snapshot backups** of your **Desktop** and **Documents** folders into a single timestamped directory per run (`backup_YYYYMMDD-HHMMSS`). The design favors **native OS tools only** (no Python, Node, or other runtimes): Bash on Unix-like systems, **robocopy** / **PowerShell** on Windows.

Each run is **additive**: it creates a new folder under your backup root. Your **original** Desktop and Documents are **read for copying only**—they are not deleted or overwritten by the backup step.

---

## Features

- **One snapshot per run** under a configurable backup root (default: `Desktop\backups` on Windows, `~/Desktop/backups` on Unix when using default path resolution).
- **Shared exclusions** (recursive directory names + shortcut-like file patterns) to skip heavy or redundant trees—see [Exclusions](#exclusions).
- **Optional compression** of the copied `Desktop` / `Documents` trees inside the run folder (gzip tar on Unix; zip/tar on Windows depending on script).
- **Optional retention** by **count** and/or **age**—only **`backup_*`** folders under the backup root are removed, never your live profile folders.
- **Logging** and **manifests** (`manifest.json` or `manifest.txt`) per run where supported.

---

## Repository layout

| Location | Description |
|----------|-------------|
| [`unix/backup_desktop.sh`](unix/backup_desktop.sh) | Bash implementation: prefers **rsync**, then **tar** pipe, then **find + cp** with the same excludes. |
| [`windows/backup_desktop.ps1`](windows/backup_desktop.ps1) | Full-featured PowerShell: JSON manifest, `-Compress`, `-RetentionDays`, `-RetentionCount`, `-WhatIf`. |
| [`windows/backup_desktop.cmd`](windows/backup_desktop.cmd) | **cmd.exe** + **robocopy** only (no PowerShell). Smaller surface for locked-down PCs. |
| [`windows/backup_desktop_ps1.cmd`](windows/backup_desktop_ps1.cmd) | Launches `backup_desktop.ps1` with `ExecutionPolicy Bypass`. |
| [`tests/`](tests/) | Self-tests using fake sources and temp dirs—see [`tests/BACKUP_TESTS.md`](tests/BACKUP_TESTS.md). |
| [`unix/BACKUP_UNIX.md`](unix/BACKUP_UNIX.md) | Unix CLI, paths, manifest schema, retention details. |
| [`windows/BACKUP_WINDOWS.md`](windows/BACKUP_WINDOWS.md) | Windows scripts, env vars, robocopy notes. |

---

## Which script should I use?

| Environment | Script | Notes |
|-------------|--------|--------|
| Linux / macOS / WSL | `unix/backup_desktop.sh` | Make executable: `chmod +x unix/backup_desktop.sh` |
| Git Bash on Windows | `unix/backup_desktop.sh` | Same as Unix; needs a Unix-like environment (e.g. Git Bash). |
| Windows (recommended) | `windows/backup_desktop.ps1` or `windows/backup_desktop_ps1.cmd` | Richest options; use launcher if execution policy blocks scripts. |
| Windows (no PowerShell) | `windows/backup_desktop.cmd` | Vista+; manifest is `manifest.txt`; retention by count via env only. |

---

## Quick start

### Unix / Git Bash

```bash
./unix/backup_desktop.sh
```

Optional:

```bash
./unix/backup_desktop.sh --backup-root /path/to/backups --compress --retention-count 5
```

Environment: `BACKUP_ROOT`, optional `BACKUP_SOURCE_DESKTOP` / `BACKUP_SOURCE_DOCUMENTS` for custom sources.

### Windows (PowerShell)

From the repo (or install scripts into your `PATH` as you prefer):

```powershell
.\windows\backup_desktop.ps1
```

Examples:

```powershell
.\windows\backup_desktop.ps1 -BackupRoot "D:\backups" -Compress -RetentionDays 30 -RetentionCount 12
.\windows\backup_desktop.ps1 -WhatIf   # lists what robocopy would copy; no backup folder content
```

### Windows (cmd only)

```cmd
windows\backup_desktop.cmd
```

Optional env vars: `BACKUP_ROOT`, `BACKUP_COMPRESS=1`, `BACKUP_RETENTION_COUNT`, `BACKUP_DRY_RUN=1`. See [`windows/BACKUP_WINDOWS.md`](windows/BACKUP_WINDOWS.md).

---

## Safety

- **Sources:** Desktop and Documents are **copied**, not moved. The backup step does **not** delete your originals.
- **Retention / compression:** Deletes or replaces data only **inside** the current run directory (e.g. uncompressed folders replaced by archives **after** copy) or **old `backup_*` directories** under your **backup root** when you enable retention—not your real Desktop/Documents paths.

---

## Exclusions

These are applied **recursively** (by directory name or file pattern) on both platforms unless you change the scripts.

**Directories (examples):** `node_modules`, `venv`, `.venv`, `backups`, `.git`, `.mypy_cache`, `.pytest_cache`, `.ruff_cache`, `__pycache__`

**Files (patterns):** `*.lnk`, `*.url` (Windows-style shortcuts; not generic `*.exe` exclusion)

Robocopy on Windows also uses **`/XJ`** to skip junction points under Documents where appropriate.

---

## Requirements

| Platform | Typical requirements |
|----------|----------------------|
| **Unix script** | `bash`; **rsync** *or* **tar** *or* **find** + **cp** (see script header); `sed`, `tee`, etc. for manifest/logging. |
| **Windows .ps1** | PowerShell 5.1+ or **pwsh**; **robocopy** (included in Windows). |
| **Windows .cmd** | **cmd.exe**, **robocopy**, optional **tar.exe** for compression (Windows 10+ often has it). |

---

## Tests

Automated checks use isolated temp directories and **never** touch your real Desktop/Documents. See **[`tests/BACKUP_TESTS.md`](tests/BACKUP_TESTS.md)** for how to run Unix, cmd-only, and PowerShell test suites.

---

## Contributing / editor settings

- **[`.editorconfig`](.editorconfig)** — `*.sh` uses **LF**; `*.cmd` / `*.bat` use **UTF-8 without BOM** (BOM breaks `cmd.exe` on the first line); `*.ps1` uses UTF-8 BOM and CRLF per project rules.
- **[`.gitattributes`](.gitattributes)** — enforces LF for `*.sh` in Git.

---

## License / project rules

This repository follows the conventions in [`.cursor/rules/project-overview.mdc`](.cursor/rules/project-overview.mdc) (idempotent runs, stderr for errors, timestamps in folder names, etc.).

For full command references, manifest fields, and edge cases, use the platform docs linked in [Repository layout](#repository-layout).
