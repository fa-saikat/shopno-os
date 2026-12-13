# Runbook: Remove BIOS Files and Non-Commercial Assets from Git History

> One-off procedure. PRs #128–#131 removed console BIOS files, saves, non-commercial EmulationStation themes, scraped media and dev-machine leftovers from the gaming edition. They are gone from `dev`, but every commit since `6d705955` (2026-09-02) still holds them, and so do the tags and both public repos. This runbook removes them from history.

**Who runs it:** the maintainer, by hand, on a machine with push access to `fa-saikat/shopno-os` and `JaduPC/shopno-os`. Do not automate it. Do not let an agent run it unless the maintainer explicitly says so and goes step by step.

**Point of no return:** step 6 (the force-push). Everything before it is local and can be thrown away.

**Rehearsed:** steps 4 and 5 were run in full on a local copy on 2026-12-14, with `dev` at `c4863ec1`. The expected values below come from that run.

---

## Table of Contents

1. [What gets removed](#1-what-gets-removed)
2. [What changes for everyone](#2-what-changes-for-everyone)
3. [Pre-checks](#3-pre-checks)
4. [Back up](#4-back-up)
5. [Rewrite and verify (local)](#5-rewrite-and-verify-local)
6. [Push](#6-push)
7. [Clean up the other copies](#7-clean-up-the-other-copies)
8. [Follow-ups](#8-follow-ups)
9. [Rollback](#9-rollback)
10. [Checklist](#10-checklist)

---

## 1. What gets removed

All paths are under `editions/gaming/config/includes.chroot/`. Counts are distinct paths across all of history, measured on 2026-12-14.

| Group | Path | Paths | Why |
|---|---|---|---|
| Console BIOS and firmware | `opt/RetroPie/BIOS/` (whole folder, including `dc/`, `fbneo/`, `mame2003/`, `palettes/` and the README) | 56 | Copyrighted by the console makers |
| | `opt/retropie/libretrocores/lr-vecx/{fast,skip,system}.bin` | 3 | Vectrex firmware |
| Save files | `opt/retropie/configs/psp/PSP/SAVEDATA/` | 3 | Game saves from the dev machine |
| | `opt/retropie/configs/n64/mupen64plus/save/` | 3 | Game saves from the dev machine |
| Themes | `etc/emulationstation/themes/` (carbon-2021, ComicBook, ComicBook_4-3, ComicBook_SE-Wheelart) | 2,304 | CC BY-NC-SA: commercial distribution prohibited |
| Scraped media | `opt/retropie/configs/all/emulationstation/downloaded_images/` | 73 | Box art scraped from third-party databases |
| | `opt/retropie/configs/all/emulationstation/gamelists/<system>/gamelist.xml` for 12 systems (not `retropie/`) | 12 | Scraped descriptions |
| Dev-machine leftovers | `*.lpl`, `*.bak`, `*.pyc`, `es_log.txt*` anywhere in the gaming overlay | 48 | Play history, logs and backups |

Together that is 2,502 paths and about 1,040 distinct blobs, 124 MB uncompressed. Nothing else changes: no file that is on `dev` today is touched, so `dev`'s tree is identical after the rewrite (step 5.4 checks this).

No ROMs were ever committed. A scan of every path in history for ROM, disc-image and save extensions found only the two N64 saves above.

---

## 2. What changes for everyone

- **Almost every commit gets a new hash.** Commits that contain the files change because their trees change. On top of that, filter-repo removes every commit signature, and a commit without its signature is a different commit. GitHub signs the merge commits it creates, so every commit from the first GitHub merge onwards (`fe3032c9`, PR #4, 2026-03-16) changes too. In the rehearsal, 367 of 382 commits changed. Only the 15 commits before that merge keep their hashes.
- **The tags `v1.0`, `v2.2` and `v2.3` move** to the rewritten commits. They are annotated but not GPG-signed, so nothing needs re-signing. The tag messages and taggers stay the same. GitHub's release pages and their "Source code" archives follow the tag name, so they point at the clean commits afterwards.
- **Commit signatures are gone.** The merge commits GitHub signed no longer show as verified. filter-repo has no option to keep them.
- **Commit hashes quoted in `CHANGELOG.md` (156) and in `docs/` (2) become stale.** Step 8.1 updates them from filter-repo's commit map.
- **Links to old commits** in issues, PR comments and elsewhere stop resolving once GitHub purges the old objects.
- **Every existing clone is poisoned.** A `git pull` and `git push` from any clone made before the rewrite would bring the files back. Every clone is deleted and re-cloned (step 7).
- **Closed PRs keep the old history** in their read-only `refs/pull/*` refs until GitHub Support removes them (step 7.1). That covers the 82 PRs opened on `fa-saikat/shopno-os` since 2026-09-02 (including #128–#131) and the 5 Dependabot PRs on `JaduPC/shopno-os`.

The published gaming ISOs 2.2 and 2.3 contain the BIOS files and themes too. The git rewrite doesn't touch them. They are handled in step 8.3.

---

## 3. Pre-checks

Run these from a working clone that is up to date. Any surprise means stop.

**3.1 Nothing is in flight.** No open PRs, nobody else pushing, no release in progress.

```bash
gh pr list -R fa-saikat/shopno-os --state open
gh pr list -R JaduPC/shopno-os --state open
```

Both lists should be empty, or hold only Dependabot PRs on JaduPC (closed in step 6.4).

**3.2 Know every ref that holds the history.** On 2026-12-14 these were:

| Repo | Ref | Plan |
|---|---|---|
| fa-saikat | `dev`, `main` | Rewrite and force-push |
| fa-saikat | tags `v1.0`, `v2.2`, `v2.3` | Rewrite and force-push |
| fa-saikat | `fix/remove-console-bios`, `fix/gaming-per-user-setup`, `fix/remove-nc-theme`, `fix/gaming-home-paths` | Merged (#128–#131); delete before the rewrite |
| fa-saikat | `main-backup-before-reset` | Its only change not in `main` is the `roms/` line in `.gitignore`, which `dev` has. Delete before the rewrite |
| JaduPC | `dev`, `main`, tags `v1.0`, `v2.2`, `v2.3` | Mirror of the above, force-push |
| JaduPC | 5 `dependabot/github_actions/*` branches | Delete, and close their PRs |

Check for new ones:

```bash
git ls-remote --heads --tags git@github.com:fa-saikat/shopno-os.git
git ls-remote --heads --tags git@github.com:JaduPC/shopno-os.git
```

Anything not in the table gets a plan before you go on.

**3.3 No forks.** Both repos had 0 forks on 2026-12-14. A fork keeps its own copy and needs its owner to delete it.

```bash
gh api repos/fa-saikat/shopno-os -q .forks_count
gh api repos/JaduPC/shopno-os -q .forks_count
```

**3.4 List every other copy.** Write the list down now; step 7 works through it.

- this machine's working clone (and any other clone on it, such as a test clone);
- the self-hosted `iso-builder` runner's checkout (`_work/shopno-os/` in its runner folder);
- any other machine with a clone.

**3.5 Tools.** `git-filter-repo` 2.47 or later (it has `--sensitive-data-removal`):

```bash
git filter-repo --version
```

**3.6 Branch protection.** Neither repo protects `dev` or `main` today, so force-pushes are allowed. If that changes, lift the protection for the push and restore it after.

---

## 4. Back up

Make a complete copy before touching anything. Use a folder outside any working clone, for example `~/shopno-rewrite/`.

```bash
mkdir ~/shopno-rewrite && cd ~/shopno-rewrite
git clone --mirror git@github.com:fa-saikat/shopno-os.git backup.git
git -C backup.git bundle create ../shopno-os-before-rewrite.bundle --all
git -C backup.git bundle verify ../shopno-os-before-rewrite.bundle
git -C backup.git rev-parse refs/heads/dev refs/heads/main
```

Write down the two hashes. `dev` should be the commit the tested 2.3.1 ISO was built from, or a docs-only commit after it.

Record the BIOS and theme blob IDs. Step 5.4 uses them to prove they're gone. Three files in the old BIOS folder (`fbneo/hiscore.dat`, `mame2003/cheat.dat`, `mame2003/hiscore.dat`) are byte-identical to metadata files that stay under `opt/retropie/libretrocores/*/metadata/`, so blobs still used on `dev` are left out of the list:

```bash
git -C backup.git ls-tree -r refs/heads/dev | awk '{print $3}' | sort -u > kept-blobs.txt
git -C backup.git log --all --format= --raw --no-abbrev --no-renames -- \
    editions/gaming/config/includes.chroot/opt/RetroPie/BIOS \
    editions/gaming/config/includes.chroot/etc/emulationstation/themes \
  | awk '$4 !~ /^0+$/ {print $4}' | sort -u \
  | comm -23 - kept-blobs.txt > purged-blobs.txt
wc -l purged-blobs.txt
```

On 2026-12-14 this listed 968 blobs.

The bundle and `backup.git` contain the BIOS files. Keep them private, never push them anywhere, and delete them once 2.3.1 is out and nothing needs restoring.

Then delete the stale branches from section 3.2 on `fa-saikat`:

```bash
git push git@github.com:fa-saikat/shopno-os.git --delete \
  fix/remove-console-bios fix/gaming-per-user-setup \
  fix/remove-nc-theme fix/gaming-home-paths main-backup-before-reset
```

They are in the backup if anything needs them.

---

## 5. Rewrite and verify (local)

### 5.1 Fresh clone

`--sensitive-data-removal` wants a fresh clone, so it can fetch every ref without risking local work.

```bash
cd ~/shopno-rewrite
git clone git@github.com:fa-saikat/shopno-os.git rewrite
cd rewrite
```

### 5.2 Paths file

Save this as `~/shopno-rewrite/purge-paths.txt`. Plain lines are paths (a trailing `/` means a folder); `regex:` lines are Python regular expressions matched against the whole path.

```text
# Console BIOS and firmware
editions/gaming/config/includes.chroot/opt/RetroPie/BIOS/
editions/gaming/config/includes.chroot/opt/retropie/libretrocores/lr-vecx/fast.bin
editions/gaming/config/includes.chroot/opt/retropie/libretrocores/lr-vecx/skip.bin
editions/gaming/config/includes.chroot/opt/retropie/libretrocores/lr-vecx/system.bin

# Save files
editions/gaming/config/includes.chroot/opt/retropie/configs/psp/PSP/SAVEDATA/
editions/gaming/config/includes.chroot/opt/retropie/configs/n64/mupen64plus/save/

# Non-commercial EmulationStation themes
editions/gaming/config/includes.chroot/etc/emulationstation/themes/

# Scraped box art and game lists (the retropie/ menu gamelist is not scraped and stays)
editions/gaming/config/includes.chroot/opt/retropie/configs/all/emulationstation/downloaded_images/
regex:^editions/gaming/config/includes\.chroot/opt/retropie/configs/all/emulationstation/gamelists/(arcade|dreamcast|gb|gba|gbc|mame-libretro|megadrive|n64|psp|psx|segacd|wii)/gamelist\.xml$

# Dev-machine leftovers: play history, logs, backups, bytecode
regex:^editions/gaming/config/includes\.chroot/.*\.(lpl|bak|pyc)$
regex:^editions/gaming/config/includes\.chroot/(.*/)?es_log\.txt(\.bak)?$
```

### 5.3 Rewrite

```bash
git filter-repo --sensitive-data-removal --invert-paths \
  --paths-from-file ../purge-paths.txt
```

It fetches every ref first (including `refs/pull/*`), rewrites them all, and prints the first changed commit(s) and cleanup instructions at the end. In the rehearsal it took under 20 seconds and reported `You rewrote 367 (of 382) commits` and first changed commit `fe3032c9eca70643bf6a858a4836b476fa04aade`.

Its closing advice says to run `git push --force --mirror origin`. **Don't.** `origin` is still set, and `--mirror` would push every local ref (including the stale branches and `refs/pull/*`) and delete server refs that aren't local. Use the explicit pushes in step 6.

Copy filter-repo's records out of the clone straight away. Step 7.1 needs the first changed commits and step 8.1 needs the commit map:

```bash
cp -r .git/filter-repo ../filter-repo-records
cat ../filter-repo-records/first-changed-commits
```

### 5.4 Verify

All of these must pass before anything is pushed. If one fails, delete `rewrite/` and start again from 5.1.

**`dev`'s files are unchanged.** The tree hash must equal the old `dev`'s tree:

```bash
git rev-parse 'refs/heads/dev^{tree}'
git -C ../backup.git rev-parse 'refs/heads/dev^{tree}'
```

For `dev` at `c4863ec1` (the 2.3.1 candidate) the tree is `4de345dba339b0a903f30a508b99f913541745af`. If the two differ, the paths file matched something that is still on `dev`. Find it with `git diff <old dev> <new dev> --stat`, after fetching the old `dev` from the bundle into a scratch ref.

**`main` lost only the purged paths.**

```bash
diff <(git -C ../backup.git ls-tree -r --name-only refs/heads/main) \
     <(git ls-tree -r --name-only refs/heads/main) | grep '^>' ; echo "added: $?"
diff <(git -C ../backup.git ls-tree -r --name-only refs/heads/main) \
     <(git ls-tree -r --name-only refs/heads/main) | grep '^<' | sed 's/^< //' \
  | grep -vE 'includes\.chroot/(opt/RetroPie/BIOS/|etc/emulationstation/themes/|opt/retropie/configs/(all/emulationstation/(downloaded_images/|gamelists/)|psp/PSP/SAVEDATA/|n64/mupen64plus/save/)|opt/retropie/libretrocores/lr-vecx/)|\.(lpl|bak|pyc)$|es_log' ; echo "other removals: $?"
```

Both must print exit status `1` (nothing found). In the rehearsal, `main` lost 2,501 files.

**No purged path is left anywhere in history.**

```bash
git rev-list --objects --all \
  | grep -E 'includes\.chroot/(opt/RetroPie/BIOS/|etc/emulationstation/themes/|opt/retropie/configs/all/emulationstation/downloaded_images/|opt/retropie/configs/psp/PSP/SAVEDATA/|opt/retropie/configs/n64/mupen64plus/save/|opt/retropie/libretrocores/lr-vecx/[^/]*\.bin)'
```

No output.

**No purged blob is left.**

```bash
while read -r b; do git cat-file -e "$b" 2>/dev/null && echo "still here: $b"; done < ../purged-blobs.txt
```

No output.

**Refs and tags.** `dev`, `main` and the three tags exist, and each tag still has its message:

```bash
git for-each-ref --format='%(refname) %(objecttype) %(objectname:short)' refs/heads refs/tags
git tag -n1 v1.0 v2.2 v2.3
```

**Size.** `git count-objects -vH` should show the pack well below the old 348 MiB. The rehearsal got 239 MiB.

**The first changed commit is gone.**

```bash
git cat-file -t fe3032c9eca70643bf6a858a4836b476fa04aade   # must fail
```

---

## 6. Push

From here the change is public. Do the steps in order without a long gap between them.

### 6.1 Stop the mirror

`mirror.yml` force-pushes `main`, `dev` and `v*` tags to JaduPC on every push. Turn it off so it doesn't race the manual pushes:

```bash
gh workflow disable mirror.yml -R fa-saikat/shopno-os
```

Also cancel any running `build-iso.yml` jobs; their checkouts would hold the old history.

### 6.2 Push the development repo

```bash
FA=git@github.com:fa-saikat/shopno-os.git
git push --force "$FA" refs/heads/dev:refs/heads/dev refs/heads/main:refs/heads/main
git push --force "$FA" refs/tags/v1.0 refs/tags/v2.2 refs/tags/v2.3
```

Don't use `--mirror`. The local clone also has rewritten `refs/pull/*`, which GitHub refuses, and pushing exactly these refs keeps the result predictable.

### 6.3 Push the public mirror

```bash
JA=git@github.com:JaduPC/shopno-os.git
git push --force "$JA" refs/heads/dev:refs/heads/dev refs/heads/main:refs/heads/main
git push --force "$JA" refs/tags/v1.0 refs/tags/v2.2 refs/tags/v2.3
```

### 6.4 Remove the mirror's Dependabot branches

Dependabot runs on the mirror because `dependabot.yml` is mirrored. Its branches are built on the old history. Close their PRs, then delete the branches:

```bash
gh pr list -R JaduPC/shopno-os --state open --json number -q '.[].number' \
  | xargs -r -n1 gh pr close -R JaduPC/shopno-os
git ls-remote --heads "$JA" 'dependabot/*'
git push "$JA" --delete <each branch listed above>
```

Consider turning Dependabot off on `JaduPC/shopno-os` (repo Settings → Code security). Its updates belong on the development repo.

### 6.5 Turn the mirror back on and check

```bash
gh workflow enable mirror.yml -R fa-saikat/shopno-os
gh workflow run mirror.yml -R fa-saikat/shopno-os
```

When the run finishes, both repos must report the same hashes:

```bash
diff <(git ls-remote --heads --tags "$FA" | grep -E 'refs/(heads/(dev|main)|tags/v)') \
     <(git ls-remote --heads --tags "$JA" | grep -E 'refs/(heads/(dev|main)|tags/v)') && echo in sync
```

Check that the release pages for `v2.2` and `v2.3` on both repos still show their tag.

---

## 7. Clean up the other copies

### 7.1 GitHub

The force-push removes the files from the branches and tags, but GitHub keeps the old commits reachable through `refs/pull/*` and in cached views until its support team purges them. Follow the "Fully removing the data from GitHub" section of GitHub's [Removing sensitive data from a repository](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository) and open a request with GitHub Support for both `fa-saikat/shopno-os` and `JaduPC/shopno-os`. Include:

- the first changed commit(s) from `filter-repo-records/first-changed-commits`;
- that the old history is still referenced by closed pull requests, and that you want those refs and cached views removed and the repository garbage-collected.

Until Support confirms, an old commit hash still opens on github.com.

### 7.2 Clones

Every clone made before the rewrite holds the old history. Re-clone and delete the old one. Don't try to fix a clone in place.

- **This machine:** clone fresh, move over any uncommitted work by hand, then delete the old clone. Local branches such as `dev-backup` and `test/phase1` are covered by the backup bundle.
- **Self-hosted runner (`iso-builder`):** stop the runner, delete its `_work/shopno-os/` checkout, start it again. The next job clones fresh.
- **Any other machine:** same as this machine.

To check that a clone is clean, each first changed commit must be missing:

```bash
git cat-file -t <first changed commit>   # must fail with "could not get object info"
```

---

## 8. Follow-ups

### 8.1 Update the commit hashes in the changelog

In a fresh clone, on a `docs/` branch from `dev`, map each quoted hash to its new value with filter-repo's commit map:

```bash
python3 - ~/shopno-rewrite/filter-repo-records/commit-map CHANGELOG.md <<'EOF'
import re, sys
cmap = {}
for line in open(sys.argv[1]).read().splitlines()[1:]:
    old, new = line.split()
    cmap[old] = new
path = sys.argv[2]
text = open(path).read()
def swap(m):
    short = m.group(1)
    hits = [o for o in cmap if o.startswith(short)]
    if len(hits) != 1 or set(cmap[hits[0]]) == {"0"}:
        print(f"unresolved: {short}", file=sys.stderr)
        return m.group(0)
    return "`" + cmap[hits[0]][:len(short)] + "`"
open(path, "w").write(re.sub(r"`([0-9a-f]{7,12})`", swap, text))
EOF
```

In the rehearsal this updated 114 lines with nothing unresolved, and every hash in the result existed in the new history. Check any `unresolved` lines by hand, run the same script on the two files in `docs/` that quote hashes (`docs/naming-law.md` and `docs/temporary/phase-4-remediation-steps.md`), and open a PR.

### 8.2 Release 2.3.1

Release from the rewritten `dev` through [release-process.md](../release-process.md), so the `v2.3.1` tag is created on the new history and never moves.

### 8.3 Published ISOs

The 2.2 and 2.3 gaming ISOs on the download mirror contain the BIOS files and themes. Desktop and core ISOs never did (the files were only in the gaming overlay).

- Take the 2.2 and 2.3 gaming ISOs, and their checksums and signatures, off the download mirror. Point the `latest` links at 2.3.1 once it is published.
- Edit the `v2.2` and `v2.3` release notes on both repos: the gaming ISO was withdrawn, use 2.3.1.
- Update the website's download page.

### 8.4 Keep it from coming back

- The lints from #128–#131 (`check-no-firmware-blobs.sh`, `check-no-bundled-game-media.sh`, `check-no-home-paths.sh`) stop these files at PR time.
- Watch for anyone pushing from an old clone: if `git cat-file -t <first changed commit>` ever succeeds in a fresh clone, the history came back. Repeat this runbook for the new refs.

---

## 9. Rollback

- **Before step 6:** delete `~/shopno-rewrite/rewrite/`. Nothing on GitHub changed except the stale branches deleted in step 4, which can be pushed back from `backup.git` if needed.
- **After step 6, if something is badly wrong** (for example the site or CI depends on an old hash): push the old refs back from the backup with `git push --force <url> <ref>:<ref>` for `dev`, `main` and the tags, then turn the mirror on. This puts the BIOS files back in public history, so only do it to recover, and redo the rewrite soon after.
- **After GitHub Support has purged:** only the backup bundle still has the old history. Treat it as above.

---

## 10. Checklist

```
[ ] 3.1  No open PRs; nobody else pushing
[ ] 3.2  Every ref accounted for (table updated if new ones appeared)
[ ] 3.3  No forks
[ ] 3.4  List of clones written down
[ ] 3.5  git-filter-repo >= 2.47
[ ] 4    backup.git + bundle made and verified; dev/main hashes noted; purged-blobs.txt
[ ] 4    Stale fix/* branches and main-backup-before-reset deleted
[ ] 5.3  filter-repo ran; filter-repo-records copied out
[ ] 5.4  dev tree unchanged; main lost only purged paths; no purged paths or blobs left; tags intact
[ ] 6.1  mirror.yml disabled; no ISO builds running
[ ] 6.2  fa-saikat: dev, main, tags pushed
[ ] 6.3  JaduPC: dev, main, tags pushed
[ ] 6.4  JaduPC Dependabot PRs closed, branches deleted
[ ] 6.5  mirror.yml enabled and run; both repos in sync; release pages OK
[ ] 7.1  GitHub Support request sent for both repos; confirmed done
[ ] 7.2  All clones re-cloned, including the runner's
[ ] 8.1  Changelog hashes PR merged
[ ] 8.2  2.3.1 released from the rewritten dev
[ ] 8.3  2.2 and 2.3 gaming ISOs withdrawn; notes and website updated
[ ] 9    Backup bundle deleted once 2.3.1 is stable
```
