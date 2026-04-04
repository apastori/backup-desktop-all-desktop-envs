# Unix backup (`unix/backup_desktop.sh`)

This document describes the **Unix/Linux/macOS** implementation of the snapshot backup tool: a **Bash** script that copies **Desktop** and **Documents** into a single timestamped folder, with optional compression, retention, logging, and a JSON manifest.

---

## What it does (high level)

1. Resolves paths to Desktop and Documents (XDG-aware when available).
2. Resolves the backup root (argument, environment variable, or default under Desktop).
3. Creates one run directory named `backup_YYYYMMDD-HHMMSS`.
4. Copies `Desktop/` and `Documents/` into that directory with `rsync`, skipping known heavy or redundant subtrees.
5. Optionally replaces each copied folder with a **gzip-compressed tar** (`.tar.gz`).
6. Writes **`manifest.json`** and appends a line to **`logs/backup.log`**.
7. Optionally deletes old runs by **count** and/or **age**.

The script is **idempotent** in the sense that each run creates a **new** snapshot folder; it does not maintain a single rolling “mirror” tree.

---

## Requirements

| Requirement | Notes |
|-------------|--------|
| **Bash** | `#!/usr/bin/env bash`; uses `[[` not required—script uses POSIX-style `[` and Bash features (`pipefail`, `< <(…)`, arrays). |
| **rsync** | Required for copying. Typically installed on Linux; on macOS it is built-in; install via package manager if missing. |
| **tar** | Required only if `--compress` is used (`tar -czf`). |
| **find** | Used for retention by age. |
| **sed** | Used to escape double quotes in JSON paths for `manifest.json`. |
| **tee** | Used so log lines go to stderr and to the log file. |
| **date**, **mkdir**, **rm**, **ls**, **hostname**, **cd**, **pwd** | Standard userland. |

Optional:

| Tool | Purpose |
|------|-----------|
| **`xdg-user-dir`** (from **xdg-user-dirs**) | Resolves `DESKTOP` and `DOCUMENTS` when the desktop/documents paths are not `~/Desktop` and `~/Documents`. |

No Python, Ruby, or other runtimes are required.

---

## How paths are resolved

### Desktop

1. If `xdg-user-dir` exists, use `xdg-user-dir DESKTOP` when it returns an existing directory.
2. Else if **`XDG_DESKTOP_DIR`** is set and is a directory, use it.
3. Else use **`$HOME/Desktop`**.

### Documents

1. If `xdg-user-dir` exists, use `xdg-user-dir DOCUMENTS` when it returns an existing directory.
2. Else if **`XDG_DOCUMENTS_DIR`** is set and is a directory, use it.
3. Else use **`$HOME/Documents`**.

### Backup root (`BACKUP_ROOT`)

Precedence:

1. **`--backup-root DIR`** (highest)
2. Environment variable **`BACKUP_ROOT`**
3. Default: **`$(resolve_desktop)/backups`** — i.e. `…/Desktop/backups` unless Desktop was resolved elsewhere

The script runs `mkdir -p` on the backup root, then **`cd` + `pwd`** so the manifest stores an absolute, canonical path.

---

## Snapshot layout

Each successful run creates:

```text
<BACKUP_ROOT>/
  backup_20260402-143052/
    Desktop/          # copy of Desktop (or removed after compress)
    Documents/        # copy of Documents (or removed after compress)
    manifest.json
  logs/
    backup.log        # append-only, all runs
```

With **`--compress`**, after copying, each of `Desktop` and `Documents` is turned into **`Desktop.tar.gz`** and **`Documents.tar.gz`** in the same run folder, and the original directories are removed.

Run folder naming uses:

```bash
date "+backup_%Y%m%d-%H%M%S"
```

Example: `backup_20260402-143052`.

---

## Exclusions (what is not copied)

These directory **names** are excluded under each source (via `rsync --exclude=…`):

| Excluded | Reason |
|----------|--------|
| `node_modules/` | Large dependency trees |
| `venv/`, `.venv/` | Python virtual environments |
| `.mypy_cache/`, `.pytest_cache/`, `.ruff_cache/`, `__pycache__/` | Python / tool caches (any depth) |
| `backups/` | Avoid nesting previous backup trees when Desktop contains the backup root |
| `.git/` | Version control metadata; repos are usually backed up via remotes |

These names match a directory **anywhere** under Desktop or Documents (not only at the top level).

**File patterns** (basenames matching a glob) are also excluded — mainly **Windows-style shortcuts** and internet shortcuts, which are tiny pointer files and are usually omitted so the backup does not duplicate “acceso directo” / `.lnk` clutter:

| Pattern | Typical role |
|---------|----------------|
| `*.lnk` | Windows shortcut to an app or file |
| `*.url` | Internet shortcut |

**Not excluded:** `*.exe`, other binaries, or Linux `.desktop` launchers — portable apps and real files on Desktop/Documents are still copied. To drop more patterns, extend `EXCLUDE_FILE_GLOBS` in the script.

Implementation (conceptually):

```bash
rsync -a \
  --exclude='node_modules/' \
  --exclude='venv/' \
  --exclude='.venv/' \
  --exclude='backups/' \
  --exclude='.git/' \
  --exclude='.mypy_cache/' \
  --exclude='.pytest_cache/' \
  --exclude='.ruff_cache/' \
  --exclude='__pycache__/' \
  --exclude='*.lnk' \
  --exclude='*.url' \
  "$src/" "$dest/"
```

**Note:** Unlike the Windows `robocopy` script, this Unix script does not use a special “junction” flag; `rsync -a` preserves symlinks as symlinks by default. If you need to **dereference** symlinks or exclude other patterns, extend `EXCLUDE_DIR_NAMES` / `EXCLUDE_FILE_GLOBS` in the script (they feed rsync, tar, and find+cp).

---

## Command-line interface

```text
Usage: backup_desktop.sh [--compress] [--retention-days N] [--retention-count M] [--backup-root DIR]
```

| Option | Meaning |
|--------|---------|
| `--compress` | After copy, gzip-tar each of `Desktop` and `Documents` and remove the uncompressed folders. |
| `--retention-days N` | Delete run directories under `BACKUP_ROOT` whose modification time is **older than N days** (see **Retention** below). `0` disables. |
| `--retention-count M` | Keep the **M** newest `backup_*` directories (by sort order of `ls -td`); delete older ones. `0` disables. |
| `--backup-root DIR` | Destination root for all runs (overrides `BACKUP_ROOT` env). |

`-h` / `--help` prints usage and exits with status `1`.

Unknown options print an error and exit with status `1`.

---

## Environment variables

| Variable | Role |
|----------|------|
| **`BACKUP_ROOT`** | Default backup root if `--backup-root` is not passed. |

You can combine env and flags, e.g. `BACKUP_ROOT=/mnt/nas/backups ./backup_desktop.sh --compress`.

---

## Retention

- **By count:** Lists `backup_*` under `BACKUP_ROOT` with **`ls -td`**, walks newest-first, keeps the first **M** entries, **`rm -rf`**’s the rest when the index exceeds **M**.
- **By age:** **`find "$BACKUP_ROOT" -maxdepth 1 -type d -name 'backup_*' -mtime "+N"`** — entries older than **N** days (per `find` semantics) are removed with **`rm -rf`**.

If both are set, **count** runs first, then **age**. Tune carefully on macOS vs GNU: **`find -mtime`** behavior is broadly similar for daily backups, but edge cases can differ; test on your OS.

---

## Manifest and logging

### `manifest.json`

Written inside each run directory. Schema label: **`backup-desktop/1`**. Fields include:

- **`completedUtc`** — UTC timestamp (`date -u`)
- **`hostname`**
- **`backupRoot`**, **`runDir`**
- **`sources.Desktop`**, **`sources.Documents`**
- **`excludes`** — JSON array of excluded directory names (without trailing slashes)
- **`excludeFileGlobs`** — JSON array of excluded file patterns (e.g. `*.lnk`, `*.url`)
- **`compressed`** — `true` / `false`
- **`durationSec`** — wall-clock seconds (integer)
- **`copyEngine`** — which copy path ran: `"rsync"`, `"tar"`, or `"find+cp"` (see **Copy engine** in this doc)
- **`shell`** — `"bash"`

Paths are passed through **`escape_json`** (`sed` backslash and quote escaping) for safe JSON string embedding.

### `logs/backup.log`

Under **`<BACKUP_ROOT>/logs/backup.log`**. Each run appends one line:

```text
YYYY-MM-DD HH:MM:SS OK backup_YYYYMMDD-HHMMSS[ (compressed)]
```

The line is printed to **stderr** as well via **`tee -a`**.

---

## Tools and commands reference (checklist)

| Role | Command |
|------|---------|
| Interpreter | `bash` |
| Strict mode | `set -euo pipefail` |
| Copy | `rsync -a` + excludes |
| Compress | `tar -czf`, `rm -rf` |
| Time / naming | `date` |
| Paths | `mkdir`, `cd`, `pwd` |
| Retention (count) | `ls -td`, `rm -rf` |
| Retention (age) | `find`, `rm -rf` |
| Manifest JSON | `cat` heredoc, `sed` |
| Log | `tee` |
| Hostname | `hostname` |

---

## Examples

### Basic run (default locations)

```bash
chmod +x unix/backup_desktop.sh
./unix/backup_desktop.sh
```

Backups go to **`~/Desktop/backups`** (unless XDG changes Desktop).

### Custom backup root via environment

```bash
export BACKUP_ROOT="/media/external/user-backups"
./unix/backup_desktop.sh
```

### Custom root via flag

```bash
./unix/backup_desktop.sh --backup-root /srv/backups/workstation
```

### Compressed snapshots

```bash
./unix/backup_desktop.sh --compress
```

### Retention: keep last 14 runs, delete backups older than 30 days

```bash
./unix/backup_desktop.sh --retention-count 14 --retention-days 30
```

### One-liner from cron (weekly, 03:15)

```cron
15 3 * * 0 /home/you/bin/backup_desktop.sh --backup-root /mnt/nas/me --retention-count 8 >>/home/you/.local/share/backup-cron.log 2>&1
```

Adjust paths and ensure `PATH` includes `rsync` and `bash`.

### macOS: Desktop not under `~/Desktop`

If **`XDG_`** variables are unset, the script falls back to **`$HOME/Desktop`**. For custom layouts, export **`XDG_DESKTOP_DIR`** / **`XDG_DOCUMENTS_DIR`** before running, or install **xdg-user-dirs** and configure user-dirs.

---

## Exit status

- **`set -e`** causes the script to exit on the first failing command (non-zero exit), including **`rsync`** failures.
- A missing Desktop or Documents directory logs a **warning** and **skips** that tree (`return 0` in `copy_one`), so the run can still succeed for the other tree.

---

## Differences vs Windows scripts (conceptual)

| Topic | Unix `backup_desktop.sh` |
|-------|---------------------------|
| Copy engine | `rsync -a` |
| Compression | `tar -czf` |
| Manifest | `manifest.json` (same schema family as PowerShell) |
| Legacy CMD | N/A; use this `.sh` on Git Bash / WSL / native Unix |

---

## File location

- **Script:** `unix/backup_desktop.sh`
- **Line endings:** LF (see repo `.editorconfig` for `*.sh`)

---

## Troubleshooting

| Symptom | Things to check |
|---------|------------------|
| `rsync: command not found` | Install `rsync` (package manager). |
| Permission denied on destination | Write access to `BACKUP_ROOT`; run from a user that can read Desktop/Documents. |
| Empty or partial backup | Source path wrong for your locale; set **`XDG_*`** or fix `HOME`. |
| `find` retention surprises | Confirm `find` implementation (BSD vs GNU); test with `find … -print` before relying on deletes. |

---

This document matches the behavior intended by `unix/backup_desktop.sh` in this repository. If the script changes, update this file in the same change.
