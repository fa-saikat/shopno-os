#!/usr/bin/env bash
# =============================================================================
# scripts/release/publish.sh
# ShopnoOS  - Release Publisher
#
# USAGE:
#   ./scripts/release/publish.sh <profile-name> [options]
#   ./scripts/release/publish.sh shopno-os-core
#   ./scripts/release/publish.sh shopno-os-desktop-gnome --dry-run
#
# ENVIRONMENT VARIABLES (required unless --dry-run):
#   OS_MIRROR_HOST      SSH host of the mirror server
#   OS_MIRROR_USER      SSH user
#   OS_MIRROR_PATH      Remote base path  (e.g. /srv/mirror/shopno-os)
#   OS_MIRROR_SSH_KEY       Path to SSH private key (optional - uses ssh-agent otherwise)
#
# WHAT IT PUBLISHES:
#   - The ISO
#   - .sha256, .sha512 checksum files
#   - .iso.gpg signature
#   - <iso-stem>.manifest.json (required; #126)
#   - SHA256SUMS, SHA512SUMS (rolling manifests)
#
# REMOTE LAYOUT (source of truth - per-edition dirs keep editions apart):
#   <OS_MIRROR_PATH>/
#   └── <VERSION>/
#       └── <EDITION>/
#           └── <ARCH>/
#               ├── shopno-os-<VERSION>-<EDITION>-<FLAVOR>-<ARCH>-<DATE>.iso
#               ├── shopno-os-<VERSION>-<EDITION>-<FLAVOR>-<ARCH>-<DATE>.sha256
#               ├── shopno-os-<VERSION>-<EDITION>-<FLAVOR>-<ARCH>-<DATE>.sha512
#               ├── shopno-os-<VERSION>-<EDITION>-<FLAVOR>-<ARCH>-<DATE>.iso.gpg
#               ├── shopno-os-<VERSION>-<EDITION>-<FLAVOR>-<ARCH>-<DATE>.manifest.json
#               ├── SHA256SUMS
#               └── SHA512SUMS
#
# SOURCE CHECK (#126):
#   The manifest must name this ISO, match its .sha256, and record a clean
#   build from a known commit. An ISO built from a dirty or unreadable tree
#   is refused, in --dry-run too, unless --allow-dirty is given.
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB_DIR="${SCRIPT_DIR}/../lib"
# shellcheck source=../lib/common.sh
source "${LIB_DIR}/common.sh"
# shellcheck source=../lib/brand.sh
source "${LIB_DIR}/brand.sh"
# shellcheck source=../lib/profile.sh
source "${LIB_DIR}/profile.sh"
# shellcheck source=../lib/iso-name.sh
source "${LIB_DIR}/iso-name.sh"
# shellcheck source=../lib/secrets.sh
source "${LIB_DIR}/secrets.sh"

# ---------------------------------------------------------------------------
# Args
# ---------------------------------------------------------------------------
PROFILE_NAME="${1:-}"
OPT_DRY_RUN=0
OPT_ALLOW_DIRTY=0
OPT_OUTPUT_DIR=""

_usage() {
    cat >&2 <<EOF
Usage: $(basename "$0") <profile-name> [options]

Options:
  --output-dir D   Override local output dir (default: build/output/)
  --dry-run        Show what would be uploaded, do not transfer
  --allow-dirty    Publish an ISO whose manifest records a dirty working
                   tree or an unknown commit (refused by default)
  -h, --help       Show this help

Required environment (unless --dry-run):
  OS_MIRROR_HOST   Mirror server SSH host
  OS_MIRROR_USER   SSH user
  OS_MIRROR_PATH   Remote base path
  OS_MIRROR_SSH_KEY    SSH private key path (optional)
EOF
    exit 1
}

[[ $# -eq 0 ]] && _usage
shift  # consume profile name from initial positional capture above

while [[ $# -gt 0 ]]; do
    case "${1}" in
        --dry-run)     OPT_DRY_RUN=1 ;;
        --allow-dirty) OPT_ALLOW_DIRTY=1 ;;
        --output-dir)  OPT_OUTPUT_DIR="${2}"; shift ;;
        -h|--help)     _usage ;;
        *) log_error "Unknown option: ${1}"; _usage ;;
    esac
    shift
done

[[ -z "${PROFILE_NAME}" ]] && { log_error "Profile name required."; _usage; }

# ---------------------------------------------------------------------------
# Load profile
# ---------------------------------------------------------------------------
load_profile "${PROFILE_NAME}"

# ---------------------------------------------------------------------------
# Load secrets and print capability summary
# ---------------------------------------------------------------------------
load_secrets

ISO_FILENAME="$(iso_name)"
OUTPUT_DIR="${OPT_OUTPUT_DIR:-${OS_REPO_ROOT}/build/output}"

# ---------------------------------------------------------------------------
# Locate artifacts
# ---------------------------------------------------------------------------
log_step "Locating release artifacts"

declare -a ARTIFACTS=()
declare -a MISSING=()

_add_artifact() {
    local path="${1}"
    local required="${2:-true}"
    if [[ -f "${path}" ]]; then
        ARTIFACTS+=("${path}")
        log_info "  Found: $(basename "${path}")"
    elif [[ "${required}" == "true" ]]; then
        MISSING+=("$(basename "${path}")")
        log_error "  Missing (required): ${path}"
    else
        log_warn "  Missing (optional): $(basename "${path}")"
    fi
}

_add_artifact "${OUTPUT_DIR}/${ISO_FILENAME}"                         true
_add_artifact "${OUTPUT_DIR}/$(iso_checksum_filename sha256)"         true
_add_artifact "${OUTPUT_DIR}/$(iso_checksum_filename sha512)"         true
_add_artifact "${OUTPUT_DIR}/$(iso_signature_filename)"               true
_add_artifact "${OUTPUT_DIR}/$(iso_manifest_filename)"                true
_add_artifact "${OUTPUT_DIR}/SHA256SUMS"                              false
_add_artifact "${OUTPUT_DIR}/SHA512SUMS"                              false

if [[ ${#MISSING[@]} -gt 0 ]]; then
    log_error "Required artifact(s) missing - cannot publish."
    log_error "  Run a full build first: ./scripts/build/build.sh ${PROFILE_NAME}"
    exit 1
fi

# ---------------------------------------------------------------------------
# Source check: the manifest must describe this ISO and a clean, known commit
# ---------------------------------------------------------------------------
log_step "Checking the build manifest"
require_command jq

MANIFEST="${OUTPUT_DIR}/$(iso_manifest_filename)"
SHA256_FILE="${OUTPUT_DIR}/$(iso_checksum_filename sha256)"

if ! jq -e . "${MANIFEST}" > /dev/null 2>&1; then
    log_error "Manifest is not valid JSON: ${MANIFEST}"
    exit 1
fi

M_FILENAME="$(jq -r '.output.filename // empty' "${MANIFEST}")"
M_SHA256="$(jq -r '.output.sha256 // empty' "${MANIFEST}")"
M_COMMIT="$(jq -r '.source.git.commit // empty' "${MANIFEST}")"
M_BRANCH="$(jq -r '.source.git.branch // empty' "${MANIFEST}")"
M_DIRTY="$(jq -r 'if .source.git.dirty == null then "unknown" else (.source.git.dirty | tostring) end' "${MANIFEST}")"
SHA256_ACTUAL="$(awk 'NR == 1 {print $1}' "${SHA256_FILE}")"

if [[ "${M_FILENAME}" != "${ISO_FILENAME}" ]]; then
    log_error "Manifest is for '${M_FILENAME:-?}', not ${ISO_FILENAME}."
    exit 1
fi
if [[ -z "${M_SHA256}" || "${M_SHA256}" != "${SHA256_ACTUAL}" ]]; then
    log_error "Manifest sha256 (${M_SHA256:-none}) does not match $(basename "${SHA256_FILE}") (${SHA256_ACTUAL:-none})."
    exit 1
fi

log_info "  Commit : ${M_COMMIT:-unknown}${M_BRANCH:+ (${M_BRANCH})}"
log_info "  Dirty  : ${M_DIRTY}"

if [[ ! "${M_COMMIT}" =~ ^[0-9a-f]{40}$ || "${M_DIRTY}" != "false" ]]; then
    if [[ "${OPT_ALLOW_DIRTY}" -eq 1 ]]; then
        log_warn "Publishing an ISO built from a dirty tree or unknown commit (--allow-dirty)."
    else
        log_error "This ISO was built from a dirty working tree or an unknown commit."
        log_error "  Commit your changes and rebuild, or pass --allow-dirty to publish it anyway."
        exit 1
    fi
else
    log_success "Built from a clean tree at ${M_COMMIT}."
fi

# ---------------------------------------------------------------------------
# Dry run
# ---------------------------------------------------------------------------
if [[ "${OPT_DRY_RUN}" -eq 1 ]]; then
    log_step "DRY RUN - would publish:"
    REMOTE_HOST="${OS_MIRROR_HOST:-<host>}"
    REMOTE_USER="${OS_MIRROR_USER:-<user>}"
    REMOTE_PATH="${OS_MIRROR_PATH:-<path>}"
    REMOTE_DIR="${REMOTE_PATH}/${DISTRO_VERSION}/${DISTRO_EDITION}/${DISTRO_ARCH}"

    for artifact in "${ARTIFACTS[@]}"; do
        echo "  rsync $(basename "${artifact}") → ${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_DIR}/"
    done
    log_warn "Dry run complete - no files transferred."
    exit 0
fi

# ---------------------------------------------------------------------------
# Validate publish environment
# ---------------------------------------------------------------------------
require_command rsync ssh

PUBLISH_HOST="${OS_MIRROR_HOST:-}"
PUBLISH_USER="${OS_MIRROR_USER:-}"
PUBLISH_PATH="${OS_MIRROR_PATH:-}"
PUBLISH_KEY="${OS_MIRROR_SSH_KEY:-}"

require_var PUBLISH_HOST PUBLISH_USER PUBLISH_PATH

# ---------------------------------------------------------------------------
# Build SSH args
# ---------------------------------------------------------------------------
# SSH_OPTS=(-o StrictHostKeyChecking=accept-new -o BatchMode=yes)
SSH_OPTS=(-o StrictHostKeyChecking=accept-new)
[[ -n "${PUBLISH_KEY}" ]] && SSH_OPTS+=(-i "${PUBLISH_KEY}")

REMOTE_DIR="${PUBLISH_PATH}/${DISTRO_VERSION}/${DISTRO_EDITION}/${DISTRO_ARCH}"
REMOTE_TARGET="${PUBLISH_USER}@${PUBLISH_HOST}"

# ---------------------------------------------------------------------------
# Create remote directory
# ---------------------------------------------------------------------------
log_step "Preparing remote directory: ${REMOTE_TARGET}:${REMOTE_DIR}"
ssh "${SSH_OPTS[@]}" "${REMOTE_TARGET}" "mkdir -p '${REMOTE_DIR}'"

# ---------------------------------------------------------------------------
# Transfer artifacts
# ---------------------------------------------------------------------------
log_step "Uploading artifacts (${#ARTIFACTS[@]} files)"

RSYNC_OPTS=(
    -av
    --progress
    --checksum           # compare by checksum, not mtime (ISO mtime changes)
    -e "ssh ${SSH_OPTS[*]}"
)

rsync "${RSYNC_OPTS[@]}" \
    "${ARTIFACTS[@]}" \
    "${REMOTE_TARGET}:${REMOTE_DIR}/"

log_success "Upload complete."

# ---------------------------------------------------------------------------
# Remote: update symlinks  (latest → <DATE>)
# ---------------------------------------------------------------------------
log_step "Updating 'latest' symlinks on mirror"

ISO_STEM="$(iso_stem)"
LATEST_STEM="${DISTRO_ID}-${DISTRO_VERSION}-${DISTRO_EDITION}-${DISTRO_FLAVOR}-${DISTRO_ARCH}-latest"

ssh "${SSH_OPTS[@]}" "${REMOTE_TARGET}" bash <<REMOTE_SCRIPT
set -euo pipefail
cd '${REMOTE_DIR}'

# ISO
[[ -f '${ISO_FILENAME}' ]] && ln -sf '${ISO_FILENAME}' '${LATEST_STEM}.iso'

# Checksums
[[ -f '${ISO_STEM}.sha256' ]] && ln -sf '${ISO_STEM}.sha256' '${LATEST_STEM}.sha256'
[[ -f '${ISO_STEM}.sha512' ]] && ln -sf '${ISO_STEM}.sha512' '${LATEST_STEM}.sha512'
[[ -f '${ISO_FILENAME}.gpg' ]] && ln -sf '${ISO_FILENAME}.gpg' '${LATEST_STEM}.iso.gpg'

echo "Latest symlinks updated."
REMOTE_SCRIPT

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
log_step "Publish complete"
log_success "Released: ${ISO_FILENAME}"
log_info "  Mirror : https://${PUBLISH_HOST}/$(basename "${PUBLISH_PATH}")/${DISTRO_VERSION}/${DISTRO_EDITION}/${DISTRO_ARCH}/"
log_info "  Latest : https://${PUBLISH_HOST}/$(basename "${PUBLISH_PATH}")/${DISTRO_VERSION}/${DISTRO_EDITION}/${DISTRO_ARCH}/${LATEST_STEM}.iso"
