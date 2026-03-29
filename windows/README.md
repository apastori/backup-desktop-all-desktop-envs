# Windows backup scripts

## Desktop backup

Backs up the Desktop folder. **`backup-desktop.cmd`** compresses each subdirectory separately and top-level files into `Desktop\backups\desktop-YYYYMMDD-HHMMSS/`. Large archives are split into 500 MB volumes (`.7z.001`, `.7z.002`, …).

**Exclusions:** Scripts must not compress `node_modules` (Node.js projects) or `venv` / `.venv` (Python virtual environments).

| Script | Use when |
|--------|----------|
| `backup-desktop.cmd` | **Recommended.** Per-directory compression + split when large. Requires 7-Zip. |
| `backup_desktop_ps1.cmd` | Invokes PowerShell script (ExecutionPolicy Bypass). |
| `backup-desktop.ps1` | Run directly if PowerShell script execution is allowed. |

Output: `Desktop\backups\desktop-YYYYMMDD-HHMMSS\` containing `SubdirName.7z`, `files.7z` (or `.7z.001`, `.7z.002` if split).

## Usage

```cmd
windows\backup-desktop.cmd
```

Or double-click in Explorer. Uses native tool (Compress-Archive / tar) first; **7-Zip** if native is unavailable.
