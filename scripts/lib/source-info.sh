#!/usr/bin/env bash
# =============================================================================
# scripts/lib/source-info.sh
# ShopnoOS - Source provenance for builds (#126)
#
# source_info_collect <repo-root>
#   Sets and exports, unless already set (build.sh collects once at the start
#   and stamp-iso.sh inherits the values, so the record describes the tree the
#   build started from):
#     SOURCE_GIT_COMMIT   full commit hash, or "" when unknown
#     SOURCE_GIT_BRANCH   branch name, or "" (detached HEAD, as in CI)
#     SOURCE_GIT_DIRTY    true | false | unknown
#     SOURCE_GIT_CHANGES  `git status --porcelain` lines when dirty
#
#   Dirty includes untracked files: release ISOs are built from the working
#   tree (ADR-006), so an untracked file under an includes.chroot ships.
#
#   Builds run as root in a repo owned by the user, so:
#   - safe.directory is set for this call only. Under sudo git already
#     trusts the invoking user's repo (SUDO_UID); from a plain root shell or
#     a container it would refuse it ("dubious ownership") and every build
#     would record "unknown";
#   - --no-optional-locks stops `git status` from rewriting .git/index as
#     root, which would leave a root-owned index the user can't update.
#
# source_info_json
#   Prints the manifest's "source" object: {"git": {commit, branch, dirty}},
#   with null for unknown values.
# =============================================================================

source_info_collect() {
    local root="${1:?source_info_collect: repo root required}"

    if [[ -n "${SOURCE_GIT_DIRTY:-}" ]]; then
        return 0
    fi

    SOURCE_GIT_COMMIT=""
    SOURCE_GIT_BRANCH=""
    SOURCE_GIT_DIRTY="unknown"
    SOURCE_GIT_CHANGES=""

    _source_git() {
        git -c safe.directory="${root}" --no-optional-locks -C "${root}" "$@"
    }

    if command -v git > /dev/null 2>&1 \
        && SOURCE_GIT_COMMIT="$(_source_git rev-parse --verify -q HEAD 2>/dev/null)"; then
        SOURCE_GIT_BRANCH="$(_source_git symbolic-ref --short -q HEAD 2>/dev/null || true)"
        local changes
        if changes="$(_source_git status --porcelain=v1 --untracked-files=all 2>/dev/null)"; then
            SOURCE_GIT_CHANGES="${changes}"
            if [[ -n "${changes}" ]]; then
                SOURCE_GIT_DIRTY="true"
            else
                SOURCE_GIT_DIRTY="false"
            fi
        fi
    else
        SOURCE_GIT_COMMIT=""
    fi

    unset -f _source_git
    export SOURCE_GIT_COMMIT SOURCE_GIT_BRANCH SOURCE_GIT_DIRTY SOURCE_GIT_CHANGES
}

source_info_json() {
    require_command jq
    jq -n \
        --arg commit "${SOURCE_GIT_COMMIT:-}" \
        --arg branch "${SOURCE_GIT_BRANCH:-}" \
        --arg dirty  "${SOURCE_GIT_DIRTY:-unknown}" \
        '{
            git: {
                commit: (if $commit == "" then null else $commit end),
                branch: (if $branch == "" then null else $branch end),
                dirty:  (if $dirty == "true" then true
                         elif $dirty == "false" then false
                         else null end)
            }
        }'
}
