#!/usr/bin/env bash
# =============================================================================
# infra/terraform/create-runner.sh
# ShopnoOS - Create (or resize, or destroy) a self-hosted runner VM, sized
# for the host it runs on
#
# USAGE:
#   ./infra/terraform/create-runner.sh [options]
#   ./infra/terraform/create-runner.sh --canary
#   ./infra/terraform/create-runner.sh --destroy --name NAME
#
# PURPOSE:
#   Reads the host (CPU threads, RAM, storage pools, KVM), suggests a VM
#   size, asks for each setting with the suggestion as default, refuses
#   values the host or the build can't take, then runs terraform in a
#   workspace named after the VM. terraform shows its plan and asks
#   before it changes anything; this script never auto-approves.
#
#   One workspace per VM: a canary and the production runner share no
#   state and no resource names, so neither can touch the other.
#
# OPTIONS:
#   --name NAME      VM, hostname, runner name, workspace
#                    (default: iso-builder-prod)
#   --canary         Shorthand: --name iso-builder-canary and
#                    labels self-hosted,linux,iso-builder-canary,kvm
#   --labels L,L     Runner labels (default: self-hosted,linux,iso-builder,kvm)
#   --vcpu N         vCPUs (2 .. host threads)
#   --memory GIB     RAM in GiB (8 .. host RAM minus 4 GiB)
#   --disk GIB       Disk in GiB (60 .. free space in the pool)
#   --pool POOL      libvirt storage pool (must exist and be active)
#   --yes            Don't prompt: take flags, else suggestions
#                    (terraform still asks before applying)
#   --plan           Plan only; change nothing
#   --destroy        Destroy the runner named by --name (terraform asks)
#   -h, --help       Show this help
#
# ENV:
#   TF_VAR_github_token  Runner registration token. If unset, one is
#                        fetched with gh (needs admin on the repo).
#
# PREREQUISITES:
#   terraform, virsh (user in the libvirt group), jq; gh unless
#   TF_VAR_github_token is set.
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB_DIR="${SCRIPT_DIR}/../../scripts/lib"

# shellcheck source-path=SCRIPTDIR source=../../scripts/lib/common.sh
source "${LIB_DIR}/common.sh"

_usage() {
    sed -n '2,/^# ====/p' "${BASH_SOURCE[0]}" | sed 's/^# \?//'
    exit "${1:-1}"
}

readonly REPO="fa-saikat/shopno-os"
readonly URI="qemu:///system"
readonly NETWORK="shopno-runner"
readonly PROD_NAME="iso-builder-prod"
readonly PROD_LABELS="self-hosted,linux,iso-builder,kvm"
readonly CANARY_NAME="iso-builder-canary"
readonly CANARY_LABELS="self-hosted,linux,iso-builder-canary,kvm"
# Build floors (variables.tf holds the same numbers).
readonly MIN_VCPU=2
readonly MIN_MEM_GIB=8
readonly MIN_DISK_GIB=60
# RAM the host keeps for itself, whatever the VM asks for.
readonly HOST_RESERVE_GIB=4

NAME=""
LABELS=""
VCPU=""
MEM=""
DISK=""
POOL=""
OPT_YES=0
OPT_PLAN=0
OPT_DESTROY=0

while [[ $# -gt 0 ]]; do
    case "${1}" in
        --name)    NAME="${2:?--name needs a value}"; shift 2 ;;
        --canary)  NAME="${CANARY_NAME}"; LABELS="${CANARY_LABELS}"; shift ;;
        --labels)  LABELS="${2:?--labels needs a value}"; shift 2 ;;
        --vcpu)    VCPU="${2:?--vcpu needs a value}"; shift 2 ;;
        --memory)  MEM="${2:?--memory needs a value}"; shift 2 ;;
        --disk)    DISK="${2:?--disk needs a value}"; shift 2 ;;
        --pool)    POOL="${2:?--pool needs a value}"; shift 2 ;;
        --yes)     OPT_YES=1; shift ;;
        --plan)    OPT_PLAN=1; shift ;;
        --destroy) OPT_DESTROY=1; shift ;;
        -h|--help) _usage 0 ;;
        -*)        log_error "Unknown option: ${1}"; _usage ;;
        *)         log_error "Unexpected positional argument: ${1}"; _usage ;;
    esac
done

[[ -t 0 ]] || OPT_YES=1

# LC_ALL=C: the script matches virsh's English output ("Active: yes").
_virsh() { LC_ALL=C virsh --connect "${URI}" "$@"; }
_tf() { terraform -chdir="${SCRIPT_DIR}" "$@"; }

# _has_line TEXT LINE -> 0 when TEXT has exactly LINE as one of its
# lines. Never pipe a command into `grep -q` here: grep -q exits on the
# first match, the writer can die of SIGPIPE, and under pipefail the
# whole pipeline then reads as "no match" (the inactive-network bug).
_has_line() { grep -Fqx -- "${2}" <<< "${1}"; }

# _workspaces -> one workspace name per line, without the "* " marker
_workspaces() { _tf workspace list 2>/dev/null | sed 's/^[* ]*//'; }

_is_uint() { [[ "${1}" =~ ^[0-9]+$ ]]; }

# _ask "Question" "suggestion" -> answer on stdout (suggestion on empty
# input, or without prompting under --yes)
_ask() {
    local question="${1}" suggestion="${2}" reply
    if [[ "${OPT_YES}" -eq 1 ]]; then
        echo "${suggestion}"
        return
    fi
    read -r -p "${question} [${suggestion}]: " reply
    echo "${reply:-${suggestion}}"
}

# _managed NAME -> 0 when workspace NAME's state holds the domain
_managed() {
    _has_line "$(_workspaces)" "${1}" || return 1
    _tf workspace select "${1}" >/dev/null
    _has_line "$(_tf state list 2>/dev/null)" 'libvirt_domain.runner'
}

require_command terraform virsh jq
_virsh list >/dev/null 2>&1 \
    || die "virsh can't reach ${URI}. Is libvirtd running, and are you in the libvirt group?"

NAME="${NAME:-${PROD_NAME}}"
[[ "${NAME}" =~ ^[a-z][a-z0-9-]{1,29}$ ]] \
    || die "Invalid name '${NAME}': 2-30 chars, lowercase letters, digits and dashes, starting with a letter."
VARFILE="${SCRIPT_DIR}/runners/${NAME}.tfvars.json"

if [[ ! -d "${SCRIPT_DIR}/.terraform" ]]; then
    log_step "terraform init"
    _tf init -input=false
fi

# -----------------------------------------------------------------------------
# Destroy
# -----------------------------------------------------------------------------
if [[ "${OPT_DESTROY}" -eq 1 ]]; then
    [[ -f "${VARFILE}" ]] \
        || die "No saved settings for '${NAME}' (${VARFILE}). Only runners created by this script can be destroyed by it."
    _managed "${NAME}" \
        || die "Workspace '${NAME}' manages no VM. Nothing to destroy."
    log_step "Destroy runner ${NAME}"
    log_warn "This removes the VM ${NAME} and its disks. The network ${NETWORK} and other runners stay."
    log_warn "The GitHub runner registration stays too: remove it under Settings -> Actions -> Runners."
    _tf destroy -var-file="${VARFILE}"
    exit 0
fi

# -----------------------------------------------------------------------------
# Host facts
# -----------------------------------------------------------------------------
log_step "Host"
THREADS="$(getconf _NPROCESSORS_ONLN)"
MEM_TOTAL_GIB=$(( $(awk '/^MemTotal:/ {print $2}' /proc/meminfo) / 1048576 ))
MEM_AVAIL_GIB=$(( $(awk '/^MemAvailable:/ {print $2}' /proc/meminfo) / 1048576 ))
MEM_MAX_GIB=$(( MEM_TOTAL_GIB - HOST_RESERVE_GIB ))

KVM="missing"
[[ -c /dev/kvm ]] && KVM="present"
NESTED="off"
for p in /sys/module/kvm_amd/parameters/nested /sys/module/kvm_intel/parameters/nested; do
    if [[ -r "${p}" ]] && [[ "$(cat "${p}")" =~ ^(1|Y)$ ]]; then
        NESTED="on"
    fi
done

echo "  CPU threads : ${THREADS}"
echo "  RAM         : ${MEM_TOTAL_GIB} GiB total, ${MEM_AVAIL_GIB} GiB available now"
echo "  /dev/kvm    : ${KVM}"
echo "  nested KVM  : ${NESTED}"

[[ "${KVM}" == "present" ]] \
    || die "/dev/kvm is missing: no hardware virtualization (enable AMD-V/VT-x in firmware)."
[[ "${MEM_MAX_GIB}" -ge "${MIN_MEM_GIB}" ]] \
    || die "This host has ${MEM_TOTAL_GIB} GiB RAM; the build needs ${MIN_MEM_GIB} GiB plus ${HOST_RESERVE_GIB} GiB for the host."
[[ "${THREADS}" -ge "${MIN_VCPU}" ]] \
    || die "This host has ${THREADS} CPU thread(s); the runner needs at least ${MIN_VCPU}."
if [[ "${NESTED}" != "on" ]]; then
    log_warn "Nested KVM is off: the boot gate inside the runner falls back to slow TCG emulation."
fi

# Pools: name and free GiB, active pools only.
declare -A POOL_FREE=()
BEST_POOL=""
while read -r p; do
    [[ -n "${p}" ]] || continue
    free_bytes="$(_virsh pool-info --bytes "${p}" | awk '/^Available:/ {print $2}')"
    POOL_FREE["${p}"]=$(( free_bytes / 1073741824 ))
    if [[ -z "${BEST_POOL}" ]] || [[ "${POOL_FREE[${p}]}" -gt "${POOL_FREE[${BEST_POOL}]}" ]]; then
        BEST_POOL="${p}"
    fi
done < <(_virsh pool-list --name)
[[ -n "${BEST_POOL}" ]] || die "No active libvirt storage pool on ${URI}."
echo "  pools       :"
for p in "${!POOL_FREE[@]}"; do
    echo "    ${p}: ${POOL_FREE[${p}]} GiB free"
done

# -----------------------------------------------------------------------------
# Name collisions
# -----------------------------------------------------------------------------
RESIZE=0
if _virsh dominfo "${NAME}" >/dev/null 2>&1; then
    if _managed "${NAME}"; then
        RESIZE=1
        log_warn "VM '${NAME}' exists and this workspace manages it: this run changes it."
        log_warn "Read terraform's plan: 'must be replaced' means the VM and its disk are rebuilt."
    else
        die "A VM named '${NAME}' exists but no workspace manages it (for example the original runner). Pick another --name, e.g. --canary."
    fi
fi

# -----------------------------------------------------------------------------
# Choices
# -----------------------------------------------------------------------------
_clamp() { local v="${1}" lo="${2}" hi="${3}"; (( v < lo )) && v="${lo}"; (( v > hi )) && v="${hi}"; echo "${v}"; }

SUG_VCPU="$(_clamp $(( THREADS - 2 )) "${MIN_VCPU}" 8)"
SUG_VCPU="$(_clamp "${SUG_VCPU}" "${MIN_VCPU}" "${THREADS}")"
SUG_MEM="$(_clamp $(( MEM_AVAIL_GIB - 2 )) "${MIN_MEM_GIB}" 16)"
SUG_MEM="$(_clamp "${SUG_MEM}" "${MIN_MEM_GIB}" "${MEM_MAX_GIB}")"
SUG_LABELS="${PROD_LABELS}"
[[ "${NAME}" == "${CANARY_NAME}" ]] && SUG_LABELS="${CANARY_LABELS}"

# Saved settings from an earlier run of this VM win over suggestions.
if [[ -f "${VARFILE}" ]]; then
    SUG_VCPU="$(jq -r '.vcpu' "${VARFILE}")"
    SUG_MEM="$(jq -r '.memory_gib' "${VARFILE}")"
    SUG_LABELS="$(jq -r '.runner_labels | join(",")' "${VARFILE}")"
fi
SAVED_POOL=""
[[ -f "${VARFILE}" ]] && SAVED_POOL="$(jq -r '.storage_pool' "${VARFILE}")"
SAVED_DISK=""
[[ -f "${VARFILE}" ]] && SAVED_DISK="$(jq -r '.disk_gib' "${VARFILE}")"

log_step "Runner ${NAME}"
LABELS="${LABELS:-$(_ask "Runner labels" "${SUG_LABELS}")}"
VCPU="${VCPU:-$(_ask "vCPUs (${MIN_VCPU}-${THREADS})" "${SUG_VCPU}")}"
MEM="${MEM:-$(_ask "Memory GiB (${MIN_MEM_GIB}-${MEM_MAX_GIB})" "${SUG_MEM}")}"
POOL="${POOL:-$(_ask "Storage pool (${!POOL_FREE[*]})" "${SAVED_POOL:-${BEST_POOL}}")}"
[[ -n "${POOL_FREE[${POOL}]+x}" ]] || die "No active pool named '${POOL}'. Active pools: ${!POOL_FREE[*]}"
# The base image (~1 GiB) shares the pool with the disk.
POOL_GIB="${POOL_FREE[${POOL}]}"
DISK_MAX=$(( POOL_GIB - 1 ))
DISK="${DISK:-$(_ask "Disk GiB (${MIN_DISK_GIB}-${DISK_MAX})" "${SAVED_DISK:-${MIN_DISK_GIB}}")}"

# -----------------------------------------------------------------------------
# Validation
# -----------------------------------------------------------------------------
_is_uint "${VCPU}" || die "vCPUs must be a whole number, got '${VCPU}'."
_is_uint "${MEM}"  || die "Memory must be whole GiB, got '${MEM}'."
_is_uint "${DISK}" || die "Disk must be whole GiB, got '${DISK}'."
(( VCPU >= MIN_VCPU )) || die "vCPUs: at least ${MIN_VCPU}."
(( VCPU <= THREADS )) \
    || die "vCPUs: ${VCPU} is more than this host's ${THREADS} CPU threads. The VM would fight the host for every core."
(( MEM >= MIN_MEM_GIB )) || die "Memory: the build needs at least ${MIN_MEM_GIB} GiB."
(( MEM <= MEM_MAX_GIB )) \
    || die "Memory: ${MEM} GiB leaves the host less than ${HOST_RESERVE_GIB} GiB of its ${MEM_TOTAL_GIB} GiB. Max here: ${MEM_MAX_GIB}."
(( DISK >= MIN_DISK_GIB )) || die "Disk: at least ${MIN_DISK_GIB} GiB."
# A resize keeps the existing disk, already counted as used in the pool.
if [[ "${RESIZE}" -eq 0 ]]; then
    (( DISK <= DISK_MAX )) || die "Disk: ${DISK} GiB doesn't fit; pool '${POOL}' has ${POOL_GIB} GiB free."
fi

IFS=',' read -r -a LABEL_ARR <<< "${LABELS}"
for l in "${LABEL_ARR[@]}"; do
    [[ "${l}" =~ ^[A-Za-z0-9._-]+$ ]] || die "Invalid label '${l}'."
done
LABEL_LINES="$(printf '%s\n' "${LABEL_ARR[@]}")"
_has_line "${LABEL_LINES}" 'self-hosted' || die "Labels must include self-hosted."

WARNINGS=0
if (( VCPU > THREADS - 2 )); then
    log_warn "vCPUs: ${VCPU} of ${THREADS} threads leaves the host little CPU while a build runs."
    WARNINGS=1
fi
if (( MEM > MEM_AVAIL_GIB )); then
    log_warn "Memory: ${MEM} GiB is more than the ${MEM_AVAIL_GIB} GiB free right now. Free RAM first, or the host may swap or kill the VM."
    WARNINGS=1
fi
if [[ "${NAME}" != "${PROD_NAME}" ]] && _has_line "${LABEL_LINES}" 'iso-builder'; then
    log_warn "'${NAME}' carries the iso-builder label: it will take production jobs from dev and PRs."
    WARNINGS=1
fi

# -----------------------------------------------------------------------------
# Summary
# -----------------------------------------------------------------------------
log_step "Summary"
echo "  name      : ${NAME} (workspace ${NAME})"
echo "  labels    : ${LABELS}"
echo "  vCPUs     : ${VCPU} of ${THREADS} host threads"
echo "  memory    : ${MEM} GiB of ${MEM_TOTAL_GIB} GiB"
echo "  disk      : ${DISK} GiB in pool ${POOL}"
echo "  network   : ${NETWORK}"
echo "  live-build: $(jq -r '.live_build.version' "${SCRIPT_DIR}/toolchain.json") (pinned, held)"
if [[ "${WARNINGS}" -eq 1 ]] && [[ "${OPT_PLAN}" -eq 0 ]]; then
    if [[ "${OPT_YES}" -eq 1 ]]; then
        die "Warnings above; rerun interactively to accept them."
    fi
    confirm "Continue despite the warnings?" || die "Stopped."
fi

# -----------------------------------------------------------------------------
# Network (shared, outside terraform)
# -----------------------------------------------------------------------------
NET_INFO="$(_virsh net-info "${NETWORK}" 2>/dev/null || true)"
if [[ -z "${NET_INFO}" ]]; then
    [[ "${OPT_PLAN}" -eq 1 ]] && log_warn "Network ${NETWORK} doesn't exist yet; apply would create it from network.xml."
    if [[ "${OPT_PLAN}" -eq 0 ]]; then
        confirm "Network ${NETWORK} doesn't exist. Define and start it from network.xml?" || die "Stopped."
        _virsh net-define "${SCRIPT_DIR}/network.xml"
        _virsh net-autostart "${NETWORK}"
        _virsh net-start "${NETWORK}"
    fi
elif ! grep -Eq '^Active:[[:space:]]+yes$' <<< "${NET_INFO}"; then
    if [[ "${OPT_PLAN}" -eq 0 ]]; then
        confirm "Network ${NETWORK} is inactive. Start it?" || die "Stopped."
        _virsh net-start "${NETWORK}"
    fi
fi

# -----------------------------------------------------------------------------
# terraform
# -----------------------------------------------------------------------------
NEW_VARFILE="$(jq -n \
    --arg name "${NAME}" --arg labels "${LABELS}" --arg pool "${POOL}" \
    --argjson vcpu "${VCPU}" --argjson mem "${MEM}" --argjson disk "${DISK}" \
    '{name: $name, runner_labels: ($labels | split(",")), vcpu: $vcpu,
      memory_gib: $mem, disk_gib: $disk, storage_pool: $pool}')"

TF_VARS=(
    -var "name=${NAME}"
    -var "runner_labels=$(jq -c '.runner_labels' <<< "${NEW_VARFILE}")"
    -var "vcpu=${VCPU}"
    -var "memory_gib=${MEM}"
    -var "disk_gib=${DISK}"
    -var "storage_pool=${POOL}"
)

if [[ "${OPT_PLAN}" -eq 1 ]]; then
    # Plan only: no workspace is created, nothing is saved.
    if _has_line "$(_workspaces)" "${NAME}"; then
        _tf workspace select "${NAME}" >/dev/null
    else
        # The default workspace holds no runner, so the plan shows a
        # clean create instead of a diff against another VM's state.
        log_info "Workspace ${NAME} doesn't exist yet; planning in the empty default workspace."
        _tf workspace select default >/dev/null
    fi
    _tf plan -input=false -lock=false "${TF_VARS[@]}"
    exit 0
fi

_tf workspace select -or-create "${NAME}" >/dev/null
log_info "terraform workspace: $(_tf workspace show)"

if [[ -z "${TF_VAR_github_token:-}" ]]; then
    require_command gh
    log_info "Fetching a runner registration token (1 h expiry) with gh"
    TF_VAR_github_token="$(gh api --method POST "repos/${REPO}/actions/runners/registration-token" --jq '.token')"
    [[ -n "${TF_VAR_github_token}" ]] || die "gh returned no registration token."
fi
export TF_VAR_github_token

mkdir -p "${SCRIPT_DIR}/runners"
echo "${NEW_VARFILE}" > "${VARFILE}"
log_info "Settings saved: ${VARFILE}"
_tf apply "${TF_VARS[@]}"

log_success "Runner ${NAME} applied. First boot takes a few minutes; check:"
echo "  gh api repos/${REPO}/actions/runners --jq '.runners[] | {name, status, labels: [.labels[].name]}'"
echo "  virsh --connect ${URI} domifaddr ${NAME}"
