#!/usr/bin/env bash
# =============================================================================
# tests/lint/check-no-bundled-game-media.sh
# ShopnoOS - Lint: No EmulationStation themes or scraped game media in overlays
#
# PURPOSE:
#   The gaming edition ships no EmulationStation themes (the ones it had were
#   licensed for non-commercial use only) and no scraped game media (box art,
#   screenshots, videos): that artwork belongs to the games' publishers.
#   Users get media for their own games by scraping with ROM Manager.
#
# WHAT IS CHECKED (every layer: base, editions/*, flavors/*, hardware/*):
#   No file under any */config/includes.chroot/ path containing
#     etc/emulationstation/themes/
#     .../emulationstation/downloaded_images/
#     .../emulationstation/downloaded_media/
#
#   The working tree is scanned, not only tracked files, because release ISOs
#   are built from a local checkout (ADR-006).
#
# EXIT CODES:
#   0 - no violations found
#   1 - violations detected
#
# USAGE:
#   ./tests/lint/check-no-bundled-game-media.sh [--repo-root <path>]
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --repo-root) REPO_ROOT="$(cd "$2" && pwd)"; shift 2 ;;
        -h|--help)   sed -n '2,26p' "${BASH_SOURCE[0]}"; exit 0 ;;
        *)           echo "unknown argument: $1" >&2; exit 1 ;;
    esac
done

cd "${REPO_ROOT}"

layer_roots=()
for d in base editions flavors hardware; do
    [[ -d "${d}" ]] && layer_roots+=("${d}")
done

echo
echo "ShopnoOS - Bundled Game Media Checker"
echo "  [info]  Repo root : ${REPO_ROOT}"
echo

violations=0
while IFS= read -r -d '' f; do
    echo "  [fail]  ${f#./}"
    violations=$((violations + 1))
done < <(find "${layer_roots[@]}" ! -type d \( \
             -path '*/config/includes.chroot/etc/emulationstation/themes/*' -o \
             -path '*/config/includes.chroot/*/emulationstation/downloaded_images/*' -o \
             -path '*/config/includes.chroot/*/emulationstation/downloaded_media/*' \
         \) -print0 | sort -z)

echo
if [[ ${violations} -gt 0 ]]; then
    echo "  [fail]  ${violations} file(s). Do not bundle EmulationStation themes or scraped game media."
    exit 1
fi
echo "  [ok]    No EmulationStation themes or scraped game media in any includes.chroot."
