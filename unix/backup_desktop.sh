#!/usr/bin/env bash
#
# Snapshot backup: copies Desktop and Documents into one timestamped folder.
#
# Usage:
#   ./backup_desktop.sh
#   BACKUP_ROOT=/path/to/backups ./backup_desktop.sh
#   ./backup_desktop.sh --compress --retention-days 30
#
# Environment:
#   BACKUP_ROOT — destination root (default: ~/Desktop/backups)
#   BACKUP_SOURCE_DESKTOP / BACKUP_SOURCE_DOCUMENTS — if set and directory exists, use instead of XDG/HOME paths (tests)
#
# Copy engine: prefers rsync -a; if rsync is missing, uses tar (cf | xf) with the same excludes; if tar is missing, find+cp -a.

set -euo pipefail

COMPRESS=0
RETENTION_DAYS=0
RETENTION_COUNT=0
BACKUP_ROOT_ARG=""
# Directory basenames excluded at any depth (shared by rsync, tar, find+cp).
EXCLUDE_DIR_NAMES=(node_modules venv .venv backups .git .mypy_cache .pytest_cache .ruff_cache __pycache__)
# File glob patterns excluded anywhere (Windows shortcuts / internet shortcuts; rsync/tar glob, find+cp matches basename).
EXCLUDE_FILE_GLOBS=('*.lnk' '*.url')

EXCLUDE_RSYNC=()
EXCLUDE_TAR=()
for _n in "${EXCLUDE_DIR_NAMES[@]}"; do
    EXCLUDE_RSYNC+=(--exclude="${_n}/")
    EXCLUDE_TAR+=(--exclude="${_n}")
done
unset _n
for _p in "${EXCLUDE_FILE_GLOBS[@]}"; do
    EXCLUDE_RSYNC+=(--exclude="${_p}")
    EXCLUDE_TAR+=(--exclude="${_p}")
done
unset _p

COPY_METHOD=""

usage() {
    echo "Usage: $0 [--compress] [--retention-days N] [--retention-count M] [--backup-root DIR]" >&2
    exit 1
}

while [ $# -gt 0 ]; do
    case "$1" in
        --compress)
            COMPRESS=1
            shift
            ;;
        --retention-days)
            [ $# -ge 2 ] || usage
            RETENTION_DAYS="$2"
            shift 2
            ;;
        --retention-count)
            [ $# -ge 2 ] || usage
            RETENTION_COUNT="$2"
            shift 2
            ;;
        --backup-root)
            [ $# -ge 2 ] || usage
            BACKUP_ROOT_ARG="$2"
            shift 2
            ;;
        -h|--help)
            usage
            ;;
        *)
            echo "Unknown option: $1" >&2
            usage
            ;;
    esac
done

# Strip CR from Windows-sourced env or CRLF checkouts so path tests and rsync see valid paths.
if [ -n "${BACKUP_SOURCE_DESKTOP:-}" ]; then
    BACKUP_SOURCE_DESKTOP="$(printf '%s' "${BACKUP_SOURCE_DESKTOP}" | tr -d '\r')"
    export BACKUP_SOURCE_DESKTOP
fi
if [ -n "${BACKUP_SOURCE_DOCUMENTS:-}" ]; then
    BACKUP_SOURCE_DOCUMENTS="$(printf '%s' "${BACKUP_SOURCE_DOCUMENTS}" | tr -d '\r')"
    export BACKUP_SOURCE_DOCUMENTS
fi
if [ -n "${BACKUP_ROOT:-}" ]; then
    BACKUP_ROOT="$(printf '%s' "${BACKUP_ROOT}" | tr -d '\r')"
    export BACKUP_ROOT
fi
if [ -n "${BACKUP_ROOT_ARG}" ]; then
    BACKUP_ROOT_ARG="$(printf '%s' "${BACKUP_ROOT_ARG}" | tr -d '\r')"
fi

resolve_desktop() {
    if [ -n "${BACKUP_SOURCE_DESKTOP:-}" ] && [ -d "${BACKUP_SOURCE_DESKTOP}" ]; then
        printf '%s' "${BACKUP_SOURCE_DESKTOP}"
        return
    fi
    if command -v xdg-user-dir >/dev/null 2>&1; then
        local desktop
        desktop="$(xdg-user-dir DESKTOP 2>/dev/null || true)"
        if [ -n "$desktop" ] && [ -d "$desktop" ]; then
            printf '%s' "$desktop"
            return
        fi
    fi
    if [ -n "${XDG_DESKTOP_DIR:-}" ] && [ -d "${XDG_DESKTOP_DIR}" ]; then
        printf '%s' "${XDG_DESKTOP_DIR}"
        return
    fi
    printf '%s' "${HOME}/Desktop"
}

resolve_documents() {
    if [ -n "${BACKUP_SOURCE_DOCUMENTS:-}" ] && [ -d "${BACKUP_SOURCE_DOCUMENTS}" ]; then
        printf '%s' "${BACKUP_SOURCE_DOCUMENTS}"
        return
    fi
    if command -v xdg-user-dir >/dev/null 2>&1; then
        local documents
        documents="$(xdg-user-dir DOCUMENTS 2>/dev/null || true)"
        if [ -n "$documents" ] && [ -d "$documents" ]; then
            printf '%s' "$documents"
            return
        fi
    fi
    if [ -n "${XDG_DOCUMENTS_DIR:-}" ] && [ -d "${XDG_DOCUMENTS_DIR}" ]; then
        printf '%s' "${XDG_DOCUMENTS_DIR}"
        return
    fi
    printf '%s' "${HOME}/Documents"
}

resolve_backup_root() {
    if [ -n "$BACKUP_ROOT_ARG" ]; then
        printf '%s' "$BACKUP_ROOT_ARG"
    elif [ -n "${BACKUP_ROOT:-}" ]; then
        printf '%s' "${BACKUP_ROOT}"
    else
        printf '%s' "$(resolve_desktop)/backups"
    fi
}

run_folder_name() {
    date "+backup_%Y%m%d-%H%M%S"
}

detect_copy_method() {
    if [ -n "${COPY_METHOD}" ]; then
        return 0
    fi
    if command -v rsync >/dev/null 2>&1; then
        COPY_METHOD="rsync"
        return 0
    fi
    if command -v tar >/dev/null 2>&1; then
        COPY_METHOD="tar"
        echo "rsync not found; using tar for copies." >&2
        return 0
    fi
    if command -v find >/dev/null 2>&1 && command -v cp >/dev/null 2>&1; then
        COPY_METHOD="findcp"
        echo "rsync not found; using find+cp for copies." >&2
        return 0
    fi
    echo "ERROR: need rsync, tar, or find and cp to copy." >&2
    exit 1
}

copy_one_findcp() {
    local src="$1" dest="$2"
    mkdir -p "$dest"
    local prune_args=()
    prune_args=(\( -name "${EXCLUDE_DIR_NAMES[0]}" )
    local idx=1
    while [ "$idx" -lt "${#EXCLUDE_DIR_NAMES[@]}" ]; do
        prune_args+=(-o -name "${EXCLUDE_DIR_NAMES[$idx]}")
        idx=$((idx + 1))
    done
    prune_args+=(\) -prune -o -print0)

    local f rel base
    while IFS= read -r -d '' f; do
        rel="${f#./}"
        [ -n "$rel" ] || continue
        base="${rel##*/}"
        case "$base" in
            *.lnk|*.url) continue ;;
        esac
        if [ -L "$src/$rel" ]; then
            mkdir -p "$(dirname "$dest/$rel")"
            cp -a "$src/$rel" "$dest/$rel"
        elif [ -d "$src/$rel" ]; then
            mkdir -p "$dest/$rel"
        else
            mkdir -p "$(dirname "$dest/$rel")"
            cp -a "$src/$rel" "$dest/$rel"
        fi
    done < <(cd "$src" && find . "${prune_args[@]}")
}

copy_one() {
    local label="$1"
    local src="$2"
    local dest="$3"

    if [ ! -d "$src" ]; then
        echo "Warning: source not found, skipping ${label}: $src" >&2
        return 0
    fi

    mkdir -p "$dest"
    echo "Copying ${label}..." >&2
    detect_copy_method

    case "${COPY_METHOD}" in
        rsync)
            rsync -a "${EXCLUDE_RSYNC[@]}" "$src/" "$dest/"
            ;;
        tar)
            (cd "$src" && tar -cf - "${EXCLUDE_TAR[@]}" .) | (cd "$dest" && tar -xf -)
            ;;
        findcp)
            copy_one_findcp "$src" "$dest"
            ;;
        *)
            echo "ERROR: unknown COPY_METHOD=${COPY_METHOD}" >&2
            exit 1
            ;;
    esac
}

escape_json() {
    printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'
}

write_manifest() {
    local run_dir="$1"
    local backup_root="$2"
    local desktop="$3"
    local documents="$4"
    local compressed="$5"
    local duration="$6"
    local copy_engine="$7"
    local host
    local compressed_bool="false"
    host="$(hostname 2>/dev/null || echo unknown)"
    if [ "$compressed" -eq 1 ]; then
        compressed_bool="true"
    fi

    local exj=""
    local _en
    for _en in "${EXCLUDE_DIR_NAMES[@]}"; do
        [ -z "$exj" ] || exj+=","
        exj+="\"$(escape_json "$_en")\""
    done
    local exf=""
    for _en in "${EXCLUDE_FILE_GLOBS[@]}"; do
        [ -z "$exf" ] || exf+=","
        exf+="\"$(escape_json "$_en")\""
    done

    cat >"${run_dir}/manifest.json" <<EOF
{
  "schema": "backup-desktop/1",
  "completedUtc": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "hostname": "$(escape_json "$host")",
  "backupRoot": "$(escape_json "$backup_root")",
  "runDir": "$(escape_json "$run_dir")",
  "sources": {
    "Desktop": "$(escape_json "$desktop")",
    "Documents": "$(escape_json "$documents")"
  },
  "excludes": [${exj}],
  "excludeFileGlobs": [${exf}],
  "compressed": ${compressed_bool},
  "durationSec": ${duration},
  "copyEngine": "$(escape_json "$copy_engine")",
  "shell": "bash"
}
EOF
    echo "Wrote manifest: ${run_dir}/manifest.json" >&2
}

append_log() {
    local backup_root="$1"
    local msg="$2"
    local log_dir="${backup_root}/logs"
    mkdir -p "$log_dir"
    echo "$(date +%Y-%m-%d\ %H:%M:%S) ${msg}" | tee -a "${log_dir}/backup.log"
}

compress_run_subfolders() {
    local run_dir="$1"
    local name
    for name in Desktop Documents; do
        local folder="${run_dir}/${name}"
        if [ ! -d "$folder" ]; then
            continue
        fi
        echo "Compressing ${name}..." >&2
        ( cd "$run_dir" && tar -czf "${name}.tar.gz" "$name" && rm -rf "$name" )
    done
}

apply_retention() {
    local backup_root="$1"
    local days="$2"
    local count="$3"

    if [ "$days" -le 0 ] && [ "$count" -le 0 ]; then
        return 0
    fi

    if [ "$count" -gt 0 ]; then
        local idx=0
        local d
        while IFS= read -r d; do
            idx=$((idx + 1))
            if [ "$idx" -gt "$count" ]; then
                echo "Removed old backup (count): $d" >&2
                rm -rf "$d"
            fi
        done < <(ls -td "${backup_root}"/backup_* 2>/dev/null || true)
    fi

    if [ "$days" -gt 0 ]; then
        find "$backup_root" -maxdepth 1 -mindepth 1 -type d -name 'backup_*' -mtime "+${days}" -print 2>/dev/null | while IFS= read -r d; do
            echo "Removed old backup (age): $d" >&2
            rm -rf "$d"
        done
    fi
}

main() {
    local start
    start="$(date +%s)"

    local desktop documents backup_root
    desktop="$(resolve_desktop)"
    documents="$(resolve_documents)"
    backup_root="$(resolve_backup_root)"
    mkdir -p "$backup_root"
    backup_root="$(cd "$backup_root" && pwd)"

    if [ -d "$desktop" ]; then
        desktop="$(cd "$desktop" && pwd)"
    fi
    if [ -d "$documents" ]; then
        documents="$(cd "$documents" && pwd)"
    fi

    local run_name dest
    run_name="$(run_folder_name)"
    dest="${backup_root}/${run_name}"
    mkdir -p "$dest"

    copy_one "Desktop" "$desktop" "${dest}/Desktop"
    copy_one "Documents" "$documents" "${dest}/Documents"

    if [ -z "${COPY_METHOD}" ]; then
        detect_copy_method
    fi
    local copy_engine="${COPY_METHOD}"
    case "${copy_engine}" in
        findcp) copy_engine="find+cp" ;;
    esac

    if [ "$COMPRESS" -eq 1 ]; then
        compress_run_subfolders "$dest"
    fi

    local end duration
    end="$(date +%s)"
    duration=$((end - start))

    write_manifest "$dest" "$backup_root" "$desktop" "$documents" "$COMPRESS" "$duration" "$copy_engine"
    local suffix=""
    if [ "$COMPRESS" -eq 1 ]; then
        suffix=" (compressed)"
    fi
    append_log "$backup_root" "OK ${run_name}${suffix}"

    apply_retention "$backup_root" "$RETENTION_DAYS" "$RETENTION_COUNT"

    echo "Backup complete: $dest" >&2
}

main
