#!/usr/bin/env bash
# =============================================================================
# tests/lint/check-no-firmware-blobs.sh
# ShopnoOS - Lint: No console BIOS or firmware files in the overlays
#
# PURPOSE:
#   The gaming edition ships no console BIOS, firmware or save files: users
#   copy their own into ~/RetroPie/BIOS. This check keeps such files from
#   coming back into any layer's includes.chroot by accident.
#
# WHAT IS CHECKED (every layer: base, editions/*, flavors/*, hardware/*):
#   1. */config/includes.chroot/opt/RetroPie/BIOS/ holds nothing but
#      README.txt.
#   2. No file named *.bin, *.rom or *.bios (any letter case) exists anywhere
#      under */config/includes.chroot/.
#
#   The working tree is scanned, not only tracked files, because release ISOs
#   are built from a local checkout (ADR-006) and ignored files ship too.
#
# EXCEPTIONS:
#   tests/lint/firmware-blob-allowlist.txt lists repo-relative paths that are
#   allowed to match check 2 (for example a legitimate firmware file a
#   package cannot provide). One path per line, # starts a comment. Each entry
#   needs a comment saying why it is allowed. Empty by default.
#
# EXIT CODES:
#   0 - no violations found
#   1 - violations detected
#
# USAGE:
#   ./tests/lint/check-no-firmware-blobs.sh [--repo-root <path>]
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --repo-root) REPO_ROOT="$(cd "$2" && pwd)"; shift 2 ;;
        -h|--help)   sed -n '2,32p' "${BASH_SOURCE[0]}"; exit 0 ;;
        *)           echo "unknown argument: $1" >&2; exit 1 ;;
    esac
done

ALLOWLIST="${REPO_ROOT}/tests/lint/firmware-blob-allowlist.txt"

declare -A allowed=()
if [[ -f "${ALLOWLIST}" ]]; then
    while IFS= read -r line || [[ -n "${line}" ]]; do
        line="${line%%#*}"
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"
        [[ -n "${line}" ]] && allowed["${line}"]=1
    done < "${ALLOWLIST}"
fi

cd "${REPO_ROOT}"

layer_roots=()
for d in base editions flavors hardware; do
    [[ -d "${d}" ]] && layer_roots+=("${d}")
done

echo
echo "ShopnoOS - Firmware Blob Checker"
echo "  [info]  Repo root : ${REPO_ROOT}"
echo "  [info]  Allowlist : ${#allowed[@]} entr$([[ ${#allowed[@]} -eq 1 ]] && echo y || echo ies)"
echo

violations=0

# Check 1: the BIOS folder holds only README.txt.
while IFS= read -r -d '' f; do
    f="${f#./}"
    [[ "$(basename "${f}")" == "README.txt" && "$(dirname "${f}")" == */opt/RetroPie/BIOS ]] && continue
    echo "  [fail]  BIOS folder must hold only README.txt: ${f}"
    violations=$((violations + 1))
done < <(find "${layer_roots[@]}" -path '*/config/includes.chroot/opt/RetroPie/BIOS/*' \
             ! -type d -print0 | sort -z)

# Check 2: no *.bin / *.rom / *.bios anywhere in includes.chroot.
while IFS= read -r -d '' f; do
    f="${f#./}"
    [[ -n "${allowed[${f}]:-}" ]] && continue
    # Already reported by check 1.
    [[ "${f}" == */config/includes.chroot/opt/RetroPie/BIOS/* ]] && continue
    echo "  [fail]  firmware-like file in includes.chroot: ${f}"
    violations=$((violations + 1))
done < <(find "${layer_roots[@]}" -path '*/config/includes.chroot/*' ! -type d \
             \( -iname '*.bin' -o -iname '*.rom' -o -iname '*.bios' \) -print0 | sort -z)

# Stale allowlist entries hide nothing but rot; report them.
for p in "${!allowed[@]}"; do
    if [[ ! -e "${p}" ]]; then
        echo "  [warn]  allowlist entry does not exist: ${p}"
    fi
done

echo
if [[ ${violations} -gt 0 ]]; then
    echo "  [fail]  ${violations} violation(s). ShopnoOS ships no console BIOS, firmware or save files."
    echo "          Remove them, or add a justified entry to tests/lint/firmware-blob-allowlist.txt."
    exit 1
fi
echo "  [ok]    No BIOS or firmware files in any includes.chroot."
