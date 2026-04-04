# Windows backup scripts

## Snapshot backup (Desktop + Documents)

Each run creates one folder: `Desktop\backups\backup_YYYYMMDD-HHmmss\` with `Desktop\` and `Documents\` copies (or `.zip` archives when compression is enabled).

**Directory exclusions (recursive):** `node_modules`, `venv`, `.venv`, `backups`, `.git`, `.mypy_cache`, `.pytest_cache`, `.ruff_cache`, `__pycache__`

**File patterns excluded:** `*.lnk`, `*.url` (shortcuts — not `*.exe`; portable apps and binaries are still copied unless you change the script).

**Robocopy** uses `/XJ` so Windows junctions under Documents (e.g. Music/Pictures) are skipped and runs stay reliable.

| Script | Role |
|--------|------|
| `backup_desktop.cmd` | **No PowerShell.** Pure `cmd.exe` + `robocopy` (Windows Vista+). Use on locked-down or legacy hosts. Writes `manifest.txt` and optional `BACKUP_*` env toggles. |
| `backup_desktop_ps1.cmd` | Runs `backup_desktop.ps1` with `ExecutionPolicy Bypass`. |
| `backup_desktop.ps1` | Full feature set: JSON `manifest.json`, `-Compress`, `-RetentionDays`, `-RetentionCount`, `-WhatIf`. |

**EditorConfig** (repo root): `*.ps1` uses UTF-8 BOM and CRLF; `*.cmd` / `*.bat` use UTF-8 **without BOM** and CRLF (a BOM breaks `cmd.exe` on the first line). **Cursor** batch rules live under `.cursor/rules/batch-scripts.mdc` (applies to `*.bat` and `*.cmd`).

**Optional (tests / advanced):** `BACKUP_SOURCE_DESKTOP` and `BACKUP_SOURCE_DOCUMENTS` override the usual Desktop and Documents paths. Automated checks live under **`tests/`** — see **`tests/BACKUP_TESTS.md`**.

## Usage (PowerShell script)

```powershell
.\backup_desktop.ps1 -BackupRoot "D:\backups" -Compress -RetentionDays 30 -RetentionCount 12
```

Or via launcher:

```cmd
windows\backup_desktop_ps1.cmd
```

- **`-BackupRoot`** — destination root (default: `%USERPROFILE%\Desktop\backups`; override with env `BACKUP_ROOT`).
- **`-Compress`** — after copy, replace each of `Desktop` / `Documents` with `Desktop.zip` / `Documents.zip` (tar when available, else `Compress-Archive`).
- **`-RetentionDays`** / **`-RetentionCount`** — optional pruning of older `backup_*` folders (0 = disabled).
- **`-WhatIf`** — `robocopy /L` only (lists files that would be copied); nothing is written under `BACKUP_ROOT`.

Logs append to `<BackupRoot>\logs\backup.log`. Each run writes `manifest.json` (PowerShell) or `manifest.txt` (legacy `.cmd`) inside the run folder.

## Usage (legacy `cmd` only)

```cmd
windows\backup_desktop.cmd
```

Optional **environment variables** (same `BACKUP_ROOT` as above):

| Variable | Meaning |
|----------|---------|
| `BACKUP_ROOT` | Destination root (default `%USERPROFILE%\Desktop\backups`). |
| `BACKUP_COMPRESS=1` | After copy, build `Desktop.zip` / `Documents.zip` with `tar.exe` if on PATH (Windows 10+). |
| `BACKUP_RETENTION_COUNT` | Keep newest N `backup_*` folders; delete older (0 = off). |
| `BACKUP_DRY_RUN=1` | `robocopy /L` only (list). |

Retention **by age** (days) is only in `backup_desktop.ps1` / Unix `backup_desktop.sh`, not in the pure `.cmd` path.
