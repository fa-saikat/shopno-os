# ADR-012: No Edition Ships an SSH Server or Client; Core Firewalls by Default

**Status:** Accepted
**Date:** 2027-01-02

## Context

`openssh-server` and `openssh-client` were in the base security list, so every edition installed them, and Debian's package enables `ssh.service` on install. The core hardening hook also wrote an sshd drop-in with `PasswordAuthentication yes` "for the live image" (#141).

live-config gives the live user a well-known password (`live`) and sudo: `user` on core, `liveuser` on desktop and gaming. So every live ISO accepted SSH logins from anyone on the same network, with a password printed in Debian's documentation, and that login led straight to root. `PermitRootLogin no` didn't help.

The same hook configured `ufw` and `fail2ban`, but neither package was in any list, so the hook skipped them without a word and core shipped with no firewall and no brute-force protection.

Other desktop distributions don't preinstall an SSH server. On installed systems the preinstalled keys were also a nuisance: SSH only worked properly after reinstalling the packages, which regenerates the host keys.

## Decision

- **No edition ships `openssh-server` or `openssh-client`.** Anyone who wants SSH installs it on the installed system, which generates fresh host keys at that point.
- **The package test forbids them.** `expected-package-counts.json` gained `forbidden_packages` (ADR-003, amended): `openssh-server` in every profile, `openssh-client` in core.
- **Core installs `ufw` and `fail2ban`** (plus `nftables` for fail2ban's ban action, since core installs no recommended packages). UFW is enabled from first boot with Debian's defaults: incoming dropped, outgoing allowed. **No port is opened**: nothing in core accepts remote connections. fail2ban's Debian `sshd` jail is in place for when an admin adds an SSH server.
- **Services the hook must enable fail the build when missing**, instead of being skipped.

## Alternatives considered

- **Keep `openssh-server`, but never start it in the live session** (a systemd drop-in with `ConditionKernelCommandLine=!boot=live`). It closes the live hole and keeps SSH on installed core systems, but still ships a server that most installs never use, with keys generated at image build time.
- **Keep SSH, with a random live password per boot, or keys only.** More moving parts in the live session for a feature the live session doesn't need.
- **Pre-open port 22 in UFW on core**, so an admin who installs SSH is reachable at once. Rejected: it opens a port for a service that isn't there. The core README gives the two commands (`apt install openssh-server`, `ufw allow OpenSSH`).

## Consequences

- No live ISO of any edition can be logged into over the network.
- Reaching an installed core system remotely takes two commands first; until `ufw allow` is run, the firewall drops the connection. This is documented in `editions/core/README.md`.
- On desktop and gaming, `openssh-client` can still arrive as a recommended package of `git`, because those profiles don't pass `--apt-recommends false` yet (#149). Only the server is forbidden there; forbid the client too once #149 lands.
- `ufw`, `fail2ban` and `nftables` are excluded from the core container image: a container's firewall belongs to its host.
