## [Unreleased]

### 🔧 Build System

- `build.sh`: when `lb build` fails, the script now prints the exit code and the path to `build.log` instead of only a stack trace (#151)
- `build.sh`: the `--jobs` option is removed. It never did anything, because `lb build` has no parallel-jobs option. CI no longer passes it (#150)
- `prepare-lb-config.sh` no longer stops with "WP_DEST: unbound variable" when the GRUB background exists but the base wallpaper doesn't (#155)
- Builds download Debian packages from `deb.debian.org` instead of `mirror.sg.gs`. A third-party mirror caught mid-sync failed single packages until its next sync, and retrying didn't help
- apt retries a failed download up to 5 times during the build (`base/config/apt/apt.conf`, build-time only, not shipped)
- Every `lb build` attempt keeps its own log in `build/logs/<profile>/`, which `clean.sh` doesn't remove, so a failed attempt's log survives a clean rebuild
- desktop/gaming `lb_config.sh`: a stray `@` argument and an output redirect (`"${@}" @>/dev/null`) are removed, so `lb config`'s messages reach the build log. The generated config is unchanged (#149)
- `intel-microcode` and `amd64-microcode` are listed in the base hardware list and checked by the package gate. live-build's firmware step already installed them; the list no longer depends on that. The container build excludes them (#173)
- CI `build-iso.yml`: the manual-run `profile` input is a fixed list, checked again by a validation step before anything uses it. The root-run cleanup only runs after that check passes, and values reach scripts through environment variables instead of being pasted into them (#144)
- CI: Lint runs once per PR push instead of twice; push-triggered lint is limited to `dev` and `main`. The ISO workflow skips the Ubuntu-only "Free disk space" cleanup on the self-hosted runner, and its outdated hosted-runner comments are updated (#162)
- Self-hosted runner: cloud-init installs the pinned live-build from snapshot.debian.org and holds it. CI no longer reinstalls it every build; a new "Check pinned toolchain" step fails early if the runner's live-build or keyring doesn't match `infra/terraform/toolchain.json`. ADR-011 supersedes ADR-004 (#181)
- `infra/terraform/create-runner.sh` creates, resizes or destroys a runner VM, sized from the host: it refuses more vCPUs than the host has threads, less than 8 GiB or more RAM than the host can spare, and disks that don't fit the chosen pool. The storage pool is no longer fixed, each VM gets its own terraform workspace, and a canary runner can run next to the current one (#181)
- `create-runner.sh`: the default runner name is `iso-builder-prod`, the production runner since the #181 cutover, and the canary is `iso-builder-canary`. It no longer warns that the production runner carries the production label
- Self-hosted runner: a job-started hook removes root-owned build leftovers before each job, so a build killed before its cleanup step no longer breaks every later checkout. Leftover chroot mounts are unmounted first, and nothing is deleted while any remain (#181)
- CI `build-iso.yml`: the end-of-job cleanup uses `rm --one-file-system`, so chroot mounts left by a failed build can't lead it into the runner's own `/dev` or `/proc` (#181)
- Self-hosted runner: cloud-init installs the latest actions/runner release, sha256-checked, instead of a pinned v2.337.0. GitHub had stopped sending jobs to a freshly built runner on the old version (#181)
- Each ISO gets its own manifest, `<iso-stem>.manifest.json`, instead of a shared `build-manifest.json` that the next edition built into the same directory overwrote (#126)
- Every ISO records its source: the commit, branch and whether the working tree was dirty (untracked files included) go into its manifest and into `/.shopno-os-build-info` on the ISO. `build.sh` reads them before the build starts and warns on a dirty tree; it never stops the build (#126)
- `publish.sh` requires the manifest and checks it names the ISO and matches its `.sha256`. It refuses to release an ISO built from a dirty tree or an unknown commit unless given `--allow-dirty`. The reasoning is in ADR-013 (#126)
- `build.sh` moves checksums, signature and manifest by the ISO's own name, so a build that crosses midnight UTC no longer leaves them behind in the build directory (#126)

### 🔒 Security

- No edition ships `openssh-server` or `openssh-client` any more. Every live ISO had SSH enabled with password login, so anyone on the same network could log in with live-config's default password and get root through sudo. Install `openssh-server` after install to get SSH; the package test now fails if an ISO contains it (#141)
- core: `ufw` and `fail2ban` are installed (they were configured but never in the package lists, so the hardening hook skipped them silently). UFW is active from first boot, dropping incoming connections. `nftables` is listed for fail2ban's ban action. Both are checked by the package test and excluded from the container image (#141)
- core: the hardening hook fails the build if a service it must enable is missing, instead of skipping it. It no longer enables `chrony`, which isn't shipped; `systemd-timesyncd` keeps time (#141)
- core: the sysctl drop-in is named from the brand variables (`90-shopno-core.conf`) instead of the old project name. A new lint, `check-no-retired-names.sh`, fails on the old name anywhere in the tree (#141)

### 📖 Documentation

- `CONTRIBUTING.md` written; README updated for 2.4 (#164)
- ADR-012 records why no edition ships SSH and core firewalls by default (#141); ADR-003 is amended for the package test's forbidden packages
- `docs/ci-cd.md`: lists all eight lint checks, names the current runner (`iso-builder-prod`), and gives the boot gate's 600s budget

## [2.3.1] - 2026-12-14

A licensing point release. The gaming edition no longer ships console BIOS files, firmware, save files, non-commercial themes or scraped media. The 2.2 and 2.3 gaming ISOs are withdrawn; use 2.3.1. The desktop and core ISOs are rebuilt at 2.3.1 with no changes beyond the version.

### 🐛 Bug Fixes

**Gaming**

- Gaming: console BIOS files are no longer included; users supply their own in `~/RetroPie/BIOS`. Save files and firmware left over from the development machine are removed too
- Gaming: users added after installation now get the same setup as the first user. The first-boot service that linked `~/RetroPie`, `~/.emulationstation` and `~/.config/retroarch` into the first user's home is removed. RetroArch's gamepad profiles, core info, assets and shaders are set in its config instead, and every new user gets the welcome-app flag from `/etc/skel`
- Gaming: the EmulationStation themes (carbon-2021 and the three ComicBook themes) are removed, because their licence forbids commercial distribution. Gaming mode uses ROM Manager, so only the EmulationStation fallback is affected
- Gaming: box art and game lists scraped on the development machine are removed; ROM Manager's Skyscraper scrape creates them for the user's own games
- Gaming: ROM folders and BIOS lookup now work for any user name, not only `jadupc`. EmulationStation, RetroArch and PPSSPP configs use `~` instead of `/home/jadupc`
- Gaming: play history, logs, backups and other files left over from the development machine are removed

### 🔧 Build System

- New lint `tests/lint/check-no-firmware-blobs.sh` fails if BIOS, firmware or `*.bin`/`*.rom`/`*.bios` files appear in any `includes.chroot`
- New lint `tests/lint/check-no-bundled-game-media.sh` fails if EmulationStation themes or scraped game media appear in any `includes.chroot`
- New lint `tests/lint/check-no-home-paths.sh` fails on `/home/<name>` paths or development-machine leftovers in any `includes.chroot` or `skel`
- Package smoke test: `kodi` is no longer a critical package for the gaming profile; it was removed in 2.3 and shopno-shell plays local media

### 📖 Documentation

- `editions/gaming/THIRD-PARTY-NOTICES.md` lists every emulator, core, script and asset the gaming edition bundles, with its licence and source
- `docs/runbooks/history-rewrite-bios.md`: how to remove the BIOS files, non-commercial themes, scraped media and dev-machine leftovers from git history and from both public repos

## [2.3] - 2026-12-12

### ✨ Features

**Desktop and gaming (xfce)**

- Shopno Menu 0.3.0, a Windows 11 style start menu, replaces Whisker Menu (`c77d6f3e`, `40e2787d`)
- Shopno Quick Settings 0.4.0, a Windows 11 style flyout for Wi-Fi, Bluetooth, volume, brightness, battery, Do not disturb and Night light, with its own tray, replaces the System Tray and PulseAudio plugins on the default panel (`b6d6a521`, `40e2787d`)
- Shopno Calendar, a panel clock with a calendar flyout, replaces Xfce's clock (`f81351ad`)
- New default panel layout and a matching "ShopnoOS 2.3.1" panel profile; "ShopnoOS 2.3" keeps Xfce's clock and "ShopnoOS 2.0" stays for the standard System Tray (`b6d6a521`, `f81351ad`)
- Shopno Desktop Look: the Padma, Krishnachura and Borsha GTK, xfwm4 and Kvantum themes, light and dark, with their wallpapers (`e49403c7`, `75c15b3f`)
- Shopno Theme Tools: palette switcher, folder icon accent colors, solid or glass panels and menus, and the Bohurupi theme that follows the wallpaper's colors (`e49403c7`, `75c15b3f`)
- Inter as the UI and window title font, and the Quintom Snow cursor theme (`ecf4dbf0`)
- Shopno Update Helper replaces the yad Update Helper; it updates apt packages and Flatpak apps from one window (`330dbe04`, `e49403c7`, `736717bb`)
- Default apps are set per file type, so images, PDFs, office documents and text files open in the right app (`ee08edb2`, `09daa014`)
- Regenerated applications menu (`f19128f5`)
- sysinfo-viewer v2.1.0 (`eaf237d5`)

**Gaming**

- Installed systems log in to shopno-shell 1.0.0~beta3, a gamepad-friendly home screen that switches between Desktop, Gaming and Smart TV modes without a logout; the live session stays on Xfce for the installer (`95a81719`, `6eeb088c`, `736717bb`)
- shopno-shell replaces the mode selector prototype and the jadupc-welcome app (`91a11e91`, `736717bb`)
- Kodi is removed; shopno-shell plays local videos, music and pictures (`7225fc2d`)
- retropie-rom-manager 2.5.1 (`ea74c2ff`, `736717bb`)
- Skyscraper 3.21.1 for scraping ROM metadata (`f96caee4`, `736717bb`)

**Core**

- Installs with the text debian-installer in live mode instead of Calamares (ADR-010) (`ed9f5eaf`)
- Core-specific GRUB menu (`6415ff55`)

**All editions**

- Shopno packages install from the JaduPc interim APT repo (`deb.fasaikat.com`, suite `uday`) instead of download hooks (`6f0bb2cd`, `40e2787d`, `736717bb`)
- Edition-themed login greeting (motd), with themes for desktop and gaming (`b0d292e3`)
- Installed systems get deb.debian.org sources with security, updates and backports instead of the build mirror (`7737f623`)
- The debian-installer initrd and the medium label in .disk/info carry ShopnoOS branding (`d6d04848`, `0089426f`)

### 🐛 Bug Fixes

- Installs done with debian-installer keep the live image's apt sources instead of a cdrom-only sources.list (`699a1d21`)
- DNS: the build uses the host's resolver, and installed systems let systemd-resolved manage DNS with fallback servers (`83c0c7fc`)
- /etc/os-release is a symlink again (`5f4f2329`)
- Bug tracker URLs point at fa-saikat/shopno-os issues (`e9b7adbf`)
- RetroArch config dirs are no longer broken submodules (`ce3bc4b5`)
- The vendored isolinux.bin is dropped (`c32626ab`)

### 🔧 Build System

- Edition skel overlays, merged after the flavor skel (`bd4cab47`, `3e620903`)
- The JaduPc interim repo and its signing key live in base/config/archives; package lists replace the checksum-pinned install hooks for Shopno packages (`6f0bb2cd`, `40e2787d`, `736717bb`)
- *.hook.binary hooks are merged from all layers (`12b6d66c`)
- Serial console and CI boot-marker support for boot testing (`54bc9f5f`, `c0c15be9`, `fb209ddb`, `3ec4fcbb`)
- Container build image: APT sources with the project repo, security pocket, Tier-B package denies, and a determinism check (`892e88a4`, `6d64da98`, `c7401ae0`, `27984764`)
- clean.sh checks privileges and verifies removal (`f92ce7f1`)
- Interactive environment setup script for a fresh build machine (`2e5dd74a`)

### 🤖 CI/CD

- ISO builds run on a self-hosted runner, with a core and desktop matrix and a blocking QEMU boot gate (`83e68f31`, `c1e46b4b`, `2ebcc02c`)
- Container build, smoke test, SBOM, vulnerability scan, keyless signing and SLSA attestation (`cce09ebc`, `6c9f6966`, `6a5d15a4`)
- Third-party actions pinned by commit SHA (`a5553c11`)
- main, dev and v* tags are mirrored to JaduPC/shopno-os; lint, ISO and container jobs run only in fa-saikat/shopno-os (`6fbcfe37`, `a6367c25`, `1c2c110b`)

### 📖 Documentation

- ADR-001 to ADR-010, covering profile composition, the boot gate, local releases, ISO-only distribution, the container supply chain and the core installer
- Project README, container guide, release-process and CI/CD docs updated to match the deployed pipeline
- GitHub releases carry source only; ISOs are published on the JaduPc mirror (`ea9e499c`, `ec4e51fb`)
- Xfce and gaming READMEs cover the interim repo packages, the 2.3.1 panel profile and the current directory layout (`63f312af`, `736717bb`)

---
**Full diff:** [v2.2...v2.3](https://github.com/fa-saikat/shopno-os/compare/v2.2...v2.3)

## [2.2] - 2026-09-13

### ✨ Features

- add gaming in VALID_EDITIONS array (`b7b1f93c`)

### 🐛 Bug Fixes

- duplicate package name (`f323d03c`)
- check duplicate packages edition and flavor wise (`3fe26bb4`)
- sync branding-guide.md with URL_* convention in urls.env (`618b0706`)
- changelog-gen minor fix (`bd360872`)
- remove profile build dir after clean (`2fb7f393`)
- grub background (`025a31fc`)
- grub background source location (`660a2cc4`)
- grub assests path (`f330de76`)
- google chrome multiple sources files (`2e2ae500`)
- post dpkg hook locking apt for too long (`e711086e`)
- iso signing (`ea7267b9`)
- Grub conflict while building iso (`63b7f2fd`)
- Unbound variable (`a899cfa4`)

### 📖 Documentation

- release process section 4.2 sanity check (`176d37a4`)
- new naming law (`373e9c87`)
- add stubs for secret env files (`342dd1bf`)
- add secret management (`a5a963c2`)
- Add git-guide (`96d6a3f3`)
- add CHANGELOG.md [v2.0] (`0caa0fa9`)
- initial commit (`3a3cf4c8`)

### 🔧 Build System

- add and source secret.sh in build pipeline (`1743a74c`)

### 🧹 Maintenance

- improve setting keybinding mechanism (`c008cff7`)
- remove em dash (`dcec82ba`)
- clean up welcome app source (`87ee8e35`)
- excluded heavy assets from tracking (`5a54fa4d`)
- add rules to ignore secrets (`386720b2`)
- Removed chrony from package list (`ca9e9997`)
- Remove duplicate package entries (`8f659209`)
- Inclusion of profile name and output directory (`a967c8f3`)
- exclusion of chroot/, binary/ (`7fdc0a92`)
- initial hooks for base, each editions and flavors (`5202d496`)
- root files — README, CHANGELOG, LICENSE, direnv (`ca69f6f8`)
- add .gitignore and .gitattributes (`e9e8d862`)

### 📦 Other

-  enforce golden rule within single layer instance (`67240371`)
- add knwon safe exclusion (`7bfaadaa`)
- scaffolders to use ${ISO_PREFIX} (`ef4bf1a6`)
- change guard variable prefix to `OS_` (`0ae2306d`)
- update hook to configure edition specific desktop (`a676eea9`)
- improve rom installer visuals, add welcome app icon (`5ec1cea6`)
- mode selection window hotkey (`c381af93`)
- add edition gaming (`bd6b155a`)
- add profile shopno-os-gaming-xfce (`2df6ba24`)
- copy edition specific background (`5a2b0c56`)
- bump version to 2.1 (`93c94192`)
- shopno-os goodies (`f71f16aa`)
- improve os-release generation (`1b060807`)
- minor tweaks (`fbed7120`)
- add support url and distro trademark (`e0aae133`)
- Update repository root variable name (`bd2429f8`)
- Add new edition and flavor (`d4410e8e`)
- Add lint test suite (`2b9ed95a`)
- Initial test pipeline stubs (`93116e8c`)
- Add build scripts (`e1f7e338`)
- initial vm and nvidia layer stubs (`6d9794fa`)
- calamares installer config and welcome-app stub (`d9e96e56`)
- initial build pipeline — build.sh, brand.sh, common.sh (`f3a1716d`)
- initial build profiles for desktop-xfce (`d011ee05`)
- initial XFCE flavor package lists and config (`fdc5922f`)
- initial desktop edition package lists and hooks (`be1befa2`)
- initial package lists, config, hooks, preseed (`5d6bcd3c`)
- initial identity, assets and branding files (`77335b22`)


## [2.1] — 2026-06-02

### ✨ Features

- add gaming in VALID_EDITIONS array (`b7b1f93c`)

### 🐛 Bug Fixes

- grub background (`025a31fc`)
- grub background source location (`660a2cc4`)
- grub assests path (`f330de76`)
- google chrome multiple sources files (`2e2ae500`)
- post dpkg hook locking apt for too long (`e711086e`)
- iso signing (`ea7267b9`)
- Grub conflict while building iso (`63b7f2fd`)
- Unbound variable (`a899cfa4`)

### 📖 Documentation

- new naming law (`373e9c87`)
- add stubs for secret env files (`342dd1bf`)
- add secret management (`a5a963c2`)
- Add git-guide (`96d6a3f3`)
- add CHANGELOG.md [v2.0] (`0caa0fa9`)
- initial commit (`3a3cf4c8`)

### 🔧 Build System

- add and source secret.sh in build pipeline (`1743a74c`)

### 🧹 Maintenance

- add rules to ignore secrets (`386720b2`)
- Removed chrony from package list (`ca9e9997`)
- Remove duplicate package entries (`8f659209`)
- Inclusion of profile name and output directory (`a967c8f3`)
- exclusion of chroot/, binary/ (`7fdc0a92`)
- initial hooks for base, each editions and flavors (`5202d496`)
- root files — README, CHANGELOG, LICENSE, direnv (`ca69f6f8`)
- add .gitignore and .gitattributes (`e9e8d862`)

### 📦 Other

- shopno-os goodies (`f71f16aa`)
- improve os-release generation (`1b060807`)
- minor tweaks (`fbed7120`)
- add support url and distro trademark (`e0aae133`)
- Update repository root variable name (`bd2429f8`)
- Add new edition and flavor (`d4410e8e`)
- Add lint test suite (`2b9ed95a`)
- Initial test pipeline stubs (`93116e8c`)
- Add build scripts (`e1f7e338`)
- initial vm and nvidia layer stubs (`6d9794fa`)
- calamares installer config and welcome-app stub (`d9e96e56`)
- initial build pipeline — build.sh, brand.sh, common.sh (`f3a1716d`)
- initial build profiles for desktop-xfce (`d011ee05`)
- initial XFCE flavor package lists and config (`fdc5922f`)
- initial desktop edition package lists and hooks (`be1befa2`)
- initial package lists, config, hooks, preseed (`5d6bcd3c`)
- initial identity, assets and branding files (`77335b22`)


## [2.0] - 2026-03-16

### Documentation

- initial commit (`3a3cf4c8`)

### Maintenance

- initial hooks for base, each editions and flavors (`5202d496`)
- root files — README, CHANGELOG, LICENSE, direnv (`ca69f6f8`)
- add .gitignore and .gitattributes (`e9e8d862`)

### Other

- initial vm and nvidia layer stubs (`6d9794fa`)
- calamares installer config and welcome-app stub (`d9e96e56`)
- initial build pipeline — build.sh, brand.sh, common.sh (`f3a1716d`)
- initial build profiles for desktop-xfce (`d011ee05`)
- initial XFCE flavor package lists and config (`fdc5922f`)
- initial desktop edition package lists and hooks (`be1befa2`)
- initial package lists, config, hooks, preseed (`5d6bcd3c`)
- initial identity, assets and branding files (`77335b22`)

