#!/usr/bin/env bash
# =============================================================================
# tests/lint/check-no-home-paths.sh
# ShopnoOS - Lint: No hardcoded home directories or dev-machine leftovers
#
# PURPOSE:
#   Files shipped in the image must work for any user name. A path such as
#   /home/jadupc/RetroPie/roms works only for a user called jadupc and breaks
#   for everyone else. Use ~ (expanded by EmulationStation, RetroArch and the
#   shell), $HOME, or a /home/* glob in scripts that loop over all users.
#
# WHAT IS CHECKED (every layer: base, editions/*, flavors/*, hardware/*, and
# the skel folders, including brand/skel-branding):
#   1. Text files under */config/includes.chroot/ or */skel/ that name a
#      specific user's home: /home/<name>, where <name> is a literal
#      (/home/*, /home/$USER and the like are fine).
#      Skipped: binary files (compiled-in build paths never run), and
#      documentation: *.md, *.txt, *.html, *.svg, README*, CHANGELOG*,
#      COPYING*, LICENSE*, and anything under doc/, docs/ or man/.
#   2. Files left over from a development machine, anywhere in those trees:
#      RetroArch history playlists (*.lpl), log files (*log*.txt, except
#      changelogs), backups (*.bak) and Python bytecode (*.pyc, __pycache__).
#
#   The working tree is scanned, not only tracked files, because release ISOs
#   are built from a local checkout (ADR-006).
#
# EXIT CODES:
#   0 - no violations found
#   1 - violations detected
#
# USAGE:
#   ./tests/lint/check-no-home-paths.sh [--repo-root <path>]
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --repo-root) REPO_ROOT="$(cd "$2" && pwd)"; shift 2 ;;
        -h|--help)   sed -n '2,33p' "${BASH_SOURCE[0]}"; exit 0 ;;
        *)           echo "unknown argument: $1" >&2; exit 1 ;;
    esac
done

cd "${REPO_ROOT}"

roots=()
for d in base editions flavors hardware brand/skel-branding; do
    [[ -d "${d}" ]] && roots+=("${d}")
done

# Files shipped into the image or into new users' homes.
shipped_files() {
    find "${roots[@]}" ! -type d \( \
        -path '*/config/includes.chroot/*' -o \
        -path '*/skel/*' -o \
        -path 'brand/skel-branding/*' \
    \) -print0
}

is_documentation() {
    local f="${1}" base="${1##*/}"
    case "${base,,}" in
        *.md|*.txt|*.html|*.htm|*.svg|readme*|changelog*|copying*|license*) return 0 ;;
    esac
    case "/${f}" in
        */doc/*|*/docs/*|*/man/*) return 0 ;;
    esac
    return 1
}

is_leftover() {
    local f="${1}" base="${1##*/}"
    case "/${f}" in
        */__pycache__/*) return 0 ;;
    esac
    case "${base,,}" in
        changelog*) return 1 ;;
        *.lpl|*.bak|*.pyc|*log*.txt) return 0 ;;
    esac
    return 1
}

echo
echo "ShopnoOS - Home Path Checker"
echo "  [info]  Repo root : ${REPO_ROOT}"
echo

violations=0
to_grep=()

while IFS= read -r -d '' f; do
    f="${f#./}"

    if is_leftover "${f}"; then
        echo "  [fail]  dev-machine leftover: ${f}"
        violations=$((violations + 1))
        continue
    fi

    is_documentation "${f}" || to_grep+=("${f}")
done < <(shipped_files | sort -z)

# One grep over all remaining files. -I skips binary files. A literal user
# name follows /home/; globs and variables (/home/*, /home/$USER, /home/${u})
# do not match.
if [[ ${#to_grep[@]} -gt 0 ]]; then
    while IFS= read -r hit; do
        echo "  [fail]  hardcoded home path: ${hit}"
        violations=$((violations + 1))
    done < <(printf '%s\0' "${to_grep[@]}" \
               | xargs -0 grep -HnIoE '/home/[A-Za-z0-9._][A-Za-z0-9._-]*' -- 2>/dev/null || true)
fi

echo
if [[ ${violations} -gt 0 ]]; then
    echo "  [fail]  ${violations} violation(s). Use ~ or \$HOME instead of /home/<name>,"
    echo "          and remove files left over from a development machine."
    exit 1
fi
echo "  [ok]    No hardcoded home paths or dev-machine leftovers."
