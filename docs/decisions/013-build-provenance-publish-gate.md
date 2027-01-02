# ADR-013: Every ISO Records Its Source Commit; Publishing, Not Building, Refuses a Dirty One

**Status:** Accepted
**Date:** 2027-01-02

## Context

During the 2.3 release nobody could tell which commit each local ISO had been built from, and one ISO turned out to predate a package removal and had to be rebuilt (#126). Two gaps caused it:

- The build recorded no source information: no commit, no sign of uncommitted changes.
- Every build wrote the same `build-manifest.json`, so when editions were built into one output directory, each overwrote the previous one's manifest, and `publish.sh` uploaded the last edition's manifest into every edition's mirror directory. The manifest was marked optional, so nothing noticed.

Releases are built locally from a working tree (ADR-006), so "which commit" is not enough on its own: uncommitted or untracked files go into the ISO too.

The release workflow in practice: most builds use `--skip-sign`; when things work, a signed build is made to test the ISOs; when those pass, the same kind of signed build is released.

## Decision

- **One manifest per ISO**, named after it: `<iso-stem>.manifest.json`, like the checksum files.
- **Record the source** in that manifest and in `/.shopno-os-build-info` on the ISO: the full commit hash, the branch (empty on a detached HEAD, as in CI), and whether the working tree was dirty. **Untracked files count as dirty**, because the build uses the working tree. The state is read once, before the build starts, so it describes the tree the build was made from.
- **A dirty tree never stops a build**, signed or not. `build.sh` warns and lists the changes.
- **`publish.sh` is the gate.** The manifest is required; it must name the ISO being published and match its `.sha256`; and it must record a clean tree at a known commit. Otherwise publishing stops, in `--dry-run` too. `--allow-dirty` overrides only the clean/known-commit part, for a deliberate exception.
- git runs with `safe.directory` set for the call (builds run as root in a user-owned repo; `sudo` is trusted through `SUDO_UID`, a plain root shell is not) and with `--no-optional-locks`, so a root build can't leave a root-owned `.git/index` behind.

## Alternatives considered

- **Refuse dirty signed builds, with `--allow-dirty` on `build.sh`.** Rejected: signed test builds of uncommitted work are routine, and a flag needed on ordinary test builds gets passed out of habit, including on the real release build. The mistake to prevent is *releasing* a dirty ISO, so the check sits where releasing happens.
- **Count only tracked changes as dirty.** Rejected: an untracked file under an `includes.chroot/` ships in the ISO.
- **Record the commit only in the manifest.** Rejected: manifests get separated from ISOs (that is how 2.3 lost track); the file inside the ISO goes wherever the ISO goes.

## Consequences

- Every ISO built after this change can be traced to a commit, from its manifest or from the ISO itself (`/run/live/medium/.shopno-os-build-info` in a live session).
- A release upload fails fast on a dirty, unknown or mismatched manifest; release-process §6.6 checks the same before signing, so the failure is usually caught earlier.
- ISOs built before this change have a shared `build-manifest.json` and no source block; the package test still reads the old name as a fallback. Published 2.3 mirror directories are not rewritten.
- The installed system does not carry the commit yet, because `/.shopno-os-build-info` lives on the boot medium: #185.
- The ISO file name and the dates recorded about a build still come from different clocks, and `publish.sh` finds an ISO by recomputing its name from today's date: #186.
