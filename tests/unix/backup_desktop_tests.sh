#!/usr/bin/env bash
#
# Self-test: fake Desktop/Documents + temp BACKUP_ROOT; exercises unix/backup_desktop.sh (retention).
# Removes the temp tree on exit (trap). Run from repo: bash tests/unix/backup_desktop_tests.sh
#
# Temp directory: under the repo (not /tmp). Git Bash / MSYS often maps /tmp differently than native
# rsync, which breaks change_dir/mkdir; repo-local paths keep bash and rsync in sync.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SH="$ROOT/unix/backup_desktop.sh"
# Repo-local temp base (see header); removed in cleanup when empty after the run dir is deleted.
TEST_TMP_ROOT="${ROOT}/.tmp_backup_selftest"

if [ ! -f "$SH" ]; then
    echo "ERROR: missing $SH" >&2
    exit 1
fi

TMP=""
cleanup() {
    if [ -n "${TMP}" ] && [ -d "${TMP}" ]; then
        echo "[tests] Removing temp: ${TMP}" >&2
        rm -rf "${TMP}"
    fi
    # Drop the parent folder if nothing else is left (normal case: only our mktemp child lived here).
    if [ -n "${TEST_TMP_ROOT}" ] && [ -d "${TEST_TMP_ROOT}" ]; then
        if rmdir "${TEST_TMP_ROOT}" 2>/dev/null; then
            echo "[tests] Removed temp base: ${TEST_TMP_ROOT}" >&2
        fi
    fi
}
trap cleanup EXIT

# Avoid TMPDIR=/tmp on MSYS2/Git Bash: native rsync may not see the same paths as bash mkdir.
mkdir -p "$TEST_TMP_ROOT"
if command -v mktemp >/dev/null 2>&1; then
    TMP="$(mktemp -d "${TEST_TMP_ROOT}/selftest.XXXXXX")"
else
    TMP="${TEST_TMP_ROOT}/selftest.$$"
    mkdir -p "$TMP"
fi
TMP="$(cd "$TMP" && pwd)"

echo "[tests] Temp root: ${TMP}" >&2

mkdir -p "${TMP}/fake/Desktop" "${TMP}/fake/Documents"
printf '%s\n' "desktop-ok" > "${TMP}/fake/Desktop/desktop_marker.txt"
printf '%s\n' "documents-ok" > "${TMP}/fake/Documents/documents_marker.txt"

export BACKUP_ROOT="${TMP}/backup_out"
export BACKUP_SOURCE_DESKTOP="${TMP}/fake/Desktop"
export BACKUP_SOURCE_DOCUMENTS="${TMP}/fake/Documents"
mkdir -p "${BACKUP_ROOT}"
BACKUP_ROOT="$(cd "${BACKUP_ROOT}" && pwd)"
export BACKUP_ROOT
BACKUP_SOURCE_DESKTOP="$(cd "${BACKUP_SOURCE_DESKTOP}" && pwd)"
BACKUP_SOURCE_DOCUMENTS="$(cd "${BACKUP_SOURCE_DOCUMENTS}" && pwd)"
export BACKUP_SOURCE_DESKTOP BACKUP_SOURCE_DOCUMENTS

echo "[tests] 1/2 backup_desktop.sh (full backup)" >&2
bash "$SH" --backup-root "${BACKUP_ROOT}"

RUN="$(find "${BACKUP_ROOT}" -maxdepth 1 -mindepth 1 -type d -name 'backup_*' | sort | tail -1)"

if [ -z "${RUN}" ] || [ ! -d "${RUN}" ]; then
    echo "ERROR: no backup_* directory under ${BACKUP_ROOT}" >&2
    exit 1
fi

if [ ! -f "${RUN}/manifest.json" ]; then
    echo "ERROR: missing manifest.json in ${RUN}" >&2
    exit 1
fi

if [ ! -f "${RUN}/Desktop/desktop_marker.txt" ] || [ ! -f "${RUN}/Documents/documents_marker.txt" ]; then
    echo "ERROR: expected marker files missing under ${RUN}" >&2
    exit 1
fi

echo "[tests] 2/2 retention (--retention-count 1, two runs)" >&2
RET_ROOT="${TMP}/retention_out"
mkdir -p "${RET_ROOT}"
RET_ROOT="$(cd "${RET_ROOT}" && pwd)"
bash "$SH" --backup-root "${RET_ROOT}" --retention-count 1
bash "$SH" --backup-root "${RET_ROOT}" --retention-count 1
COUNT="$(find "${RET_ROOT}" -maxdepth 1 -mindepth 1 -type d -name 'backup_*' 2>/dev/null | wc -l | tr -d ' ')"

if [ "${COUNT}" != "1" ]; then
    echo "ERROR: expected 1 backup_* folder after retention, got ${COUNT}" >&2
    exit 1
fi

echo "[tests] All Unix self-tests passed." >&2
exit 0
