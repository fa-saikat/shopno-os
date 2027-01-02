# CI/CD

> How ShopnoOS's GitHub Actions workflows work: what runs on what trigger, why `main` never rebuilds, what broke getting here, and what's still open.

---

## Table of Contents

1. [Overview](#1-overview)
2. [Workflows](#2-workflows)
   - [`lint-packages.yml`](#21-lint-packagesyml)
   - [`build-iso.yml`](#22-build-isoyml)
   - [`container-build.yml`](#23-container-buildyml)
   - [`mirror.yml`](#24-mirroryml)
3. [Trigger Reference](#3-trigger-reference)
4. [Branch Model — Why `main` Never Rebuilds](#4-branch-model--why-main-never-rebuilds)
5. [Toolchain Workarounds](#5-toolchain-workarounds)
6. [Package-Presence Gate](#6-package-presence-gate)
7. [Boot Gate](#7-boot-gate)
8. [Known Limits (Measured, Not Feared)](#8-known-limits-measured-not-feared)
9. [Tracked Follow-ups](#9-tracked-follow-ups)
10. [Related Docs](#10-related-docs)

---

## 1. Overview

Three workflows exist today, all under `.github/workflows/`:

| Workflow | File | Status |
|---|---|---|
| Lint | `lint-packages.yml` | Live, green, every PR and every push to `dev`/`main`, except docs-only changes (`paths-ignore`) |
| Build ISO | `build-iso.yml` | Live, matrix `core` + `desktop-xfce` on PRs, green; gaming dispatch-only |
| Build Container | `container-build.yml` | Live, all slices: prove on PR, push + sign + attest + verify on merge — see §2.3 |

Neither workflow rebuilds on `main`. A tag-triggered `release.yml` (build, sign, publish) is deliberately declined, not pending — see ADR-006; releases run locally per `docs/release-process.md`.

---

## 2. Workflows

### 2.1 `lint-packages.yml`

Runs eight fast, no-build-required checks, mostly documented in `docs/package-ownership.md` and `docs/branding-guide.md`:

1. `tests/lint/check-duplicate-packages.sh` — Golden Rule, per layer instance
2. `tests/lint/check-no-hardcoded-names.sh` — branding isolation
3. `tests/lint/check-no-retired-names.sh` — the project's old name, anywhere in the tree (#141)
4. `tests/lint/check-brand-vars-used.sh` — declared-vs-used brand variables
5. `tests/lint/check-no-firmware-blobs.sh` — no console BIOS or firmware files in overlays
6. `tests/lint/check-no-bundled-game-media.sh` — no bundled themes or scraped game media
7. `tests/lint/check-no-home-paths.sh` — no `/home/<name>` paths or dev-machine leftovers in shipped files
8. `scripts/dev/lint-packages.sh` — the same script `build.sh` runs before every build (naming convention, empty lists, package-name format, intra-list duplicates, edition/flavor duplicates, layer-policy violations)

No build, no root, no live-build toolchain — finishes in roughly 35 seconds. `paths-ignore` skips runs that can't trip a lint check at all (`docs/**`, `**/*.md`, `CHANGELOG.md`). No `workflow_dispatch` — this is a known asymmetry (see [§3](#3-trigger-reference)): there is currently no button to force a standalone lint run outside a push or PR. A branch without a PR gets no CI lint; `build.sh` still lints locally.

### 2.2 `build-iso.yml`

Builds one ISO on the self-hosted runner (`iso-builder-prod` since #181: 4 vCPU / 8 GiB today, sized per host by `infra/terraform/create-runner.sh`; nested KVM via host-passthrough) and runs both smoke tests against it:

```
Checkout
  → Free disk space (GitHub-hosted runners only; skipped on the self-hosted runner)
  → Clean apt cache and report disk
  → Install build dependencies
  → Check pinned toolchain (the runner provides live-build, pinned and held; see §5)
  → build.sh <profile> --skip-sign
  → Locate built ISO
  → Package-presence smoke test        (blocking)
  → Boot gate smoke test               (blocking since #42 graduation)
  → Upload artifacts (if: always())
  → Clean build tree (if: always() — sudo rm; the persistent workspace
    would otherwise keep root-owned dirs that break the next checkout)
```

`--skip-sign`: no GPG key lives on any CI runner. Signing stays a release-machine step via `scripts/release/sign-iso.sh`; CI proves the bits, a release blesses them. Lint is **not** skipped — `build.sh`'s own lint stage runs as defense in depth even though `lint-packages.yml` already gates the same PR.

`if: always()` on the artifact upload exists specifically so a **failed** `lb build` still uploads `build.log` — the step log alone is rarely enough to diagnose a chroot or `lb config` failure, and that's exactly the run where you want the full log.

`workflow_dispatch` takes an optional `profile` input (default `shopno-os-core`) for exercising one profile outside the PR path — this is how `desktop-xfce` was first proven and how `gaming-xfce` stays available without ever running unasked.

### 2.3 `container-build.yml`

Builds the Phase 4 OCI image from `scripts/build/build-container.sh` (privileged `mmdebstrap` rootfs under `sudo` — hosted runners disable unprivileged user namespaces, so rootless is impossible there; subtractive package projection, `buildah` assembly — no layer touched, desktop/gaming refused by guard) and exercises it, per ADR-008. Two jobs, least privilege:

```
build (contents:read only — holds no registry/OIDC rights)
  → Checkout
  → Install build dependencies (mmdebstrap, buildah, jq, skopeo + trixie keyring .deb)
  → Build OCI tarball, sudo
  → Locate tarball + manifest (dir handed back to the runner user - downstream steps run unprivileged)
  → Smoke test via docker/skopeo bridge (proves the image, not just the build)
  → Install SBOM/scan tools (pinned syft/grype with checksums — separate step, not build deps)
  → Generate SBOM, syft (blocking - no SBOM means nothing downstream has input)
  → Vulnerability scan, grype (continue-on-error — metric-first, same discipline as the boot gate)
  → Content gate, artifact package audit (blocking — denylist absence, critical set, count band per ADR-009)
  → Upload build handoff, tarball + manifest + SBOM (push events only, blocking — publish depends on it)
  → Upload SBOM + SARIF (continue-on-error — preservation never vetoes verdicts)
publish (push events only, needs: build — the sole holder of packages/id-token/attestations:write)
  → Download handoff → push edge + SHA tags (digest from the push itself, never re-read from :edge)
  → Sign digest, keyless cosign → attest SLSA provenance + SBOM → verify signature + attestations (blocking)
```

Prove on PR, push on merge: PR runs prove with zero registry writes and the `publish` job skipped — the build job cannot leak an image even on misconfiguration because it holds no write rights (least privilege, not just `if:` guards). Merges to `dev` add the GHCR push via the ephemeral per-run `GITHUB_TOKEN` (`packages: write`) — no secrets created, per narrowed ADR-006. Tags are pointers (`edge` + short-SHA now, `DISTRO_VERSION`/`stable` reserved for the release flow); verification is always digest-based. The smoke runtime is docker via a skopeo bridge (`oci-archive:` → `docker-daemon:`), not `buildah run` — rootless OCI runtimes aren't guaranteed on hosted runners, the daemon is. Slice 4 (sign/attest/verify) is live; first full push-half proof awaits quota recovery (issue #64).

### 2.4 `mirror.yml`

Mirrors `main`, `dev` and `v*` release tags one-way to [`JaduPC/shopno-os`](https://github.com/JaduPC/shopno-os), the public face of the project (website, GitHub Pages, distribution downloads). This repo (`fa-saikat/shopno-os`) stays the primary: issues, PRs, CI/CD and maintenance all happen here.

```
push to main/dev or a v* tag (or workflow_dispatch → both branches + all v* tags)
  → Checkout, full history and tags
  → git push --force <ref> → JaduPC/shopno-os over SSH
```

Auth is a write-enabled deploy key on `JaduPC/shopno-os`; its private half is the `MIRROR_DEPLOY_KEY` secret of the `mirror` environment here. It can write to that one repo and nothing else. The environment only accepts deployments from `main`, `dev` and `v*` tags, so a workflow pushed on any other ref can't read the key. Every workflow's jobs are guarded by `github.repository == 'fa-saikat/shopno-os'`, so the mirrored copies are no-ops on the mirror: no lint, no ISO build, and no container build or GHCR publish under JaduPC. Any new workflow needs the same guard.

The push is forced, so `main`/`dev` on the mirror always match this repo exactly. Never commit to those branches on `JaduPC/shopno-os`. Website/Pages content lives on a branch this workflow doesn't touch.

---

## 3. Trigger Reference

```
Push to dev or main            — triggers lint, does NOT trigger build-iso
Push to any other branch       — triggers nothing (its PR runs lint)
A PR to dev                    — triggers lint + build-iso matrix; container-build if it touches an image input (script, denylist, workflow, package lists, core profile, keyring, libs, brand)
Merge dev to main               — triggers lint, does NOT trigger build-iso
Manual dispatch                 — does NOT trigger lint, triggers build-iso (any profile) or container-build (core only)
```

This is enforced by the trigger blocks themselves, not just intended:

- `build-iso.yml` listens **only** to `pull_request: branches: [dev]` and `workflow_dispatch`. It has no `push` trigger at all — pushing directly to `dev` never fires it.
- `lint-packages.yml` listens to `push: branches: [dev, main]` (including the fast-forward merge push that lands on `main`) and to every `pull_request`. Push is branch-scoped because a push to a PR branch fires both events for one commit, with different `github.ref` values, so no concurrency group can merge them (#162). It has no `workflow_dispatch`, so manual dispatch never runs lint.
- `container-build.yml` gates `pull_request: branches: [dev]` and `push: branches: [dev]` on image-input paths (build script, denylist, workflow itself, `base/package-lists/`, `editions/core/package-lists/`, core profile, `base/config/archives/`, `scripts/lib/`, `brand/`) plus the gate's own files (content-gate test, fixture), and dispatches the chosen core-family profile (`inputs.profile`, defaulting to core). Standing rule: any file the workflow consumes belongs in the filter. Registry writes happen on push events only — PR runs prove without publishing, and the proving job holds no write/OIDC rights at all, so a PR can never leak an image even on misconfiguration.

Reading the row for "a PR to `dev`" carefully: the matrix resolves from event inputs — `pull_request` events carry none, so the run builds the full `["shopno-os-core", "shopno-os-desktop-xfce"]` set; `workflow_dispatch` builds exactly the chosen profile. Gaming never runs unasked (see [§8](#8-known-limits-measured-not-feared)).

---

## 4. Branch Model — Why `main` Never Rebuilds

Per `docs/release-process.md` §1.5 and `docs/git-guide.md`: `dev` is the authoritative branch; `main` is the stable release target and is **never committed to directly** — it only ever receives fast-forward merges of already-proven `dev` state, plus tags.

Rebuilding on `main` would mean re-proving bits that were already proven on `dev` thirty-plus minutes earlier, for a different channel — promotion, not rebuild. Release verification on `main` stays local/manual by decision (ADR-006); no tag-triggered workflow exists or is planned.

---

## 5. Toolchain Workarounds

Every item below was a real green-to-red-to-green cycle on an actual CI run, not anticipated in advance:

| Problem | Root cause | Fix |
|---|---|---|
| `lb config` died immediately | Ubuntu Noble ships no `live-build` package at all, and its own resolvable `lb` (if any) rejects flags this project requires (`--uefi-secure-boot`, `--image-name`, `--debootstrap-options`) | Pinned, checksummed Debian trixie `live-build_20250505+deb13u1_all.deb` (arch:all, needs only `cpio` + `debootstrap`), installed via `dpkg -i` before the build step (ADR-004). Since ADR-011 the self-hosted runner installs it at provisioning, held, and CI only checks it |
| `debootstrap` aborted immediately | Noble's `debian-archive-keyring` (2023.4) predates the trixie archive signing keys | Same pinned-`.deb` treatment: `debian-archive-keyring_2025.1_all.deb`, checksum-verified. Since ADR-011: trixie's own keyring, checked for a minimum version, never held |
| Desktop build died in `binary_syslinux` | A vendored `isolinux.bin` blob in the repo fought live-build's own symlink mechanism — on a host with `syslinux` installed it silently overwrote a dpkg-owned file (proven byte-identical after the fact); on a host without it (every hosted runner) `cp` refused the dangling symlink outright | Vendored blob removed (issue #40); live-build supplies its own `isolinux.bin` via the `syslinux` package |
| `xorriso` failed to extract gaming/desktop images in the package-presence gate | `xorriso` 1.5.x cannot parse ISO trees containing files over 4GB (multi-extent SUSP `CE` entries) — hit on real gaming and desktop squashfs images | `7z` fallback extraction path added to `tests/smoke/test-packages-present.sh` |
| The 7z fallback then failed on retry | `xorriso`'s partial death on the size limit leaves a **read-only** partial extraction tree behind; `7z` cannot overwrite into it | Wipe the partial tree before invoking the `7z` fallback |

Since ADR-011 the pin lives in `infra/terraform/toolchain.json`. The runner's cloud-init installs that exact live-build from snapshot.debian.org (sha256-checked, so it stays fetchable after point releases) and holds it, so `unattended-upgrades` can't move it. The workflow's "Check pinned toolchain" step reads the same file and fails before the build when live-build isn't the pinned version, isn't held, or the keyring is older than its minimum. The keyring isn't held: archive keys must keep updating. To move the pin, see `infra/terraform/README.md`, "Move the pin".

---

## 6. Package-Presence Gate

`tests/smoke/test-packages-present.sh` — **blocking**. Fast, deterministic, no virtualization involved: extracts the squashfs rootlessly (`xorriso`, with the `7z` fallback from [§5](#5-toolchain-workarounds)), single-file-extracts `var/lib/dpkg/status`, and checks the installed package set against `tests/fixtures/expected-package-counts.json`.

Design is deliberately **floor + critical-list, not exact count**: exact counts rot on every upstream Debian change and train people to bump numbers blindly without checking why. A floor catches catastrophic drops; the critical-package list catches layer-merge regressions deterministically, independent of total count drift. An optional `forbidden_packages` list fails the test when a package that must not ship is installed: `openssh-server` in every profile and `openssh-client` in core (ADR-012; ADR-003 as amended).

All three fixture profiles (`shopno-os-core`, `shopno-os-desktop-xfce`, `shopno-os-gaming-xfce`) are now validated against real built ISOs (`validated_against_real_iso: true`, with a `validated_detail` block recording the source ISO, observed count, critical-package hit rate, and validation date) — floors sit roughly 17-19% below the observed real count, a consistent cushion across all three:

| Profile | Floor (`total_min`) | Observed | Cushion |
|---|---|---|---|
| `shopno-os-core` | 650 | 784 | ~17% |
| `shopno-os-desktop-xfce` | 1500 | 1812 | ~17% |
| `shopno-os-gaming-xfce` | 1500 | 1852 | ~19% |

`gaming-xfce`'s floor is validated from a real **local** build, not a CI one — see [§8](#8-known-limits-measured-not-feared) for why gaming doesn't run on hosted CI at all.

---

## 7. Boot Gate

`tests/smoke/test-iso-boots.sh` — **blocking gate since #42 graduated**. Boots the ISO headlessly under QEMU/OVMF (UEFI path only — see the BIOS gap in [§9](#9-tracked-follow-ups)) and checks the serial log for the boot-marker service's verdict, gated on `multi-user.target` specifically rather than the edition's default target (full detail on why in `docs/decisions/002-boot-gate-target-scope.md`).

This followed the project's own non-blocking-first pattern already established for `grype` scanning in the broader DevOps plan (`distro-devops-architecture.md` §3.7): prove the check locally, run it in CI as a metric, promote to blocking once shown reliable in the actual CI environment — not the moment it merges. Graduation history: the hosted era had no `/dev/kvm`, so QEMU fell back to TCG — `core` fit the 600-second budget under TCG while `desktop-xfce` did not. T5's nested KVM retired that constraint (both legs green, run 37205116920 conducted under the new rule), and #42 closed on that evidence. Since #45 the harness exits on verdict instead of waiting out the timeout (detection time logged per run: ~30–50s core, 80–190s desktop on KVM), so the uniform budget is a cap, not a cost — typical legs complete in minutes. The budget was 300s until #181 raised it to 600s: one desktop boot on the rebuilt runner ran past 300s (its rerun took 120s), and nested KVM on an HDD-backed host varies that much.

---

## 8. Known Limits (Measured, Not Feared)

- **`/dev/kvm` now exists where builds run.** The self-hosted runner exposes nested KVM (host-passthrough CPU, builder in the `kvm` group). The old TCG-only paragraphs above describe the hosted era, kept for why the timeouts are shaped the way they are.
- **`gaming-xfce` does not run on hosted CI at all.** The gaming ISO is 10GB+ once RetroPie ROM and emulator artifacts are included, and those artifacts cannot be pushed to GitHub — only the RetroPie/emulator *configuration* is tracked in git. Its fixture floor is validated from a real local build instead.
- **`vm`-hardware target work is deliberately out of scope for now**, not an oversight. CI is scoped to `core` and `desktop` until hardware-specific build work is actually underway.
- **The legacy-BIOS boot path has no serial configuration.** `test-iso-boots.sh` exercises the UEFI (`grub-efi`) path only; a `SERIAL` directive is still needed in `base/config/bootloaders/isolinux/` and `syslinux/` before a `--bios legacy` boot would produce anything but a silent hang waiting on a console nothing is feeding (tracked as issue #30).

---

## 9. Tracked Follow-ups

- **`SOURCE_DATE_EPOCH`** — landed: exported in `build.sh` from the HEAD commit timestamp (explicit env wins). Sets up Phase 6 reproducibility work.
- **Boot-gate promotion** — landed and closed (#42): blocking on both legs since the KVM-backed evidence run; timeouts retained as budgets.
- **Container sign + attest + verify (slice 4)** — landed: keyless `cosign` sign + SLSA provenance/SBOM attestations on digests, with in-pipeline verification. First full push-half proof awaits artifact-quota recovery (issue #64).
- **Matrix build**: landed (`core` + `desktop` on PRs, `gaming` dispatch-only).
- **Self-hosted runner — landed (T5).** ISO builds run on the runner labelled `iso-builder` (`runs-on: [self-hosted, linux, iso-builder]`; the VM is `iso-builder-prod` since the #181 cutover, the original `shopno-iso-builder` is retired); the runner is Terraform-managed per `infra/terraform/README.md` (destroy/apply rebirth proven). Fork rule (D7, enforced on all three workflows): `pull_request` from forks skips every job — untrusted code runs on neither our runners nor our minutes; forks build on their own. **Container stays hosted (T6 decision, reversible):** no measured need (463 MB tarball, no KVM/disk pain) and the ISO cutover soaks first; the fork gate it was waiting for has since landed, so the move is unblocked whenever wanted. Noted in-file in `container-build.yml`. Runner VMs are created by `infra/terraform/create-runner.sh`: it sizes CPU, memory, disk and storage pool from the host, and gives each VM its own terraform workspace, so a canary (label `iso-builder-canary`) can be proven next to the production runner before cutover (#181). Besides the workflow's end-of-job cleanup, the runner has a job-started hook that removes root-owned `build/` leftovers from a job that died before its cleanup ran, so one interrupted build can't break every later checkout.
- **No `release.yml`, by decision** (ADR-006): tag-triggered build-sign-publish declined — releases stay local/manual.
- **BIOS serial console gap** (issue #30) — see [§8](#8-known-limits-measured-not-feared).
- **`lint-packages.yml` has no `workflow_dispatch`** — no way to force a standalone lint run today outside a push or PR.

---

## 10. Related Docs

- `docs/architecture.md` §13 — original CI/CD design intent (some entries here supersede it; where they conflict, this document reflects what's actually deployed)
- `docs/release-process.md` — the manual release checklist this workflow does not yet automate
- `docs/package-ownership.md`, `docs/branding-guide.md` — what `lint-packages.yml` actually enforces
- `docs/decisions/001-profile-composition-model.md`, `docs/decisions/002-boot-gate-target-scope.md`, `docs/decisions/003-package-presence-verification-design.md`, `docs/decisions/008-container-supply-chain.md`, `docs/decisions/011-runner-provisions-toolchain.md`, `docs/decisions/012-no-ssh-in-shipped-images.md` — ADRs referenced above
- `docs/devops-integration-plan.md` (local-only, gitignored), `distro-devops-architecture.md` — the broader roadmap these workflows are the first phase of

---

*This document reflects what the workflows actually do, verified line-by-line against the committed YAML — not what earlier planning docs proposed. Where the two disagree, this one wins.*
