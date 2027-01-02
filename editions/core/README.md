# Edition: `core`

## What This Edition Is

The `core` edition is ShopnoOS stripped to its functional minimum: a bootable, networkable, secure TTY environment. It is the foundation on which all other editions build — but it is also a complete, shippable product in its own right for server, container, and netboot use cases.

**Flavor:** `none` — there is no display server, no window manager, no display manager. You get a console.

## What It Includes

- Everything in `base/` (kernel, firmware, systemd, security tools)
- Essential CLI tools: network, storage, archiving, text processing
- UFW, enabled on first boot: incoming connections are dropped, outgoing allowed
- fail2ban (its Debian `sshd` jail is ready if you add an SSH server)
- systemd-timesyncd (time sync), rsyslog
- `podman` for rootless container workloads (no Docker daemon)
- Security hardening via sysctl

## What It Deliberately Excludes

| Excluded              | Reason                                    |
| --------------------- | ----------------------------------------- |
| Xorg / Wayland        | No display server — flavor responsibility |
| PipeWire / PulseAudio | Desktop audio — desktop edition           |
| NetworkManager GUI    | CLI tools only; `nmcli` available         |
| Bluetooth stack       | Disabled + not installed                  |
| Printing (CUPS)       | Not a server concern                      |
| KVM / QEMU / Docker   | Power-user tools — lives in `pro` edition |
| Any DE or WM          | Flavor layer only                         |
| OpenSSH server/client | Not shipped in any edition (#141): the live session would accept SSH logins with live-config's well-known password |

## Installing to Disk

Core has no Calamares (it needs a display server). The ISO ships **debian-installer in live mode**, text frontend only: choose **Install ShopnoOS** in the boot menu. d-i asks for disk, user and hostname, then copies the live rootfs to disk and removes the live-only packages (`live-boot`, `live-config`, …). No root password is set by default, so the first user gets `sudo`.

The installer is configured in `profiles/shopno-os-core/profile.env` (`LB_DEBIAN_INSTALLER`, `LB_DEBIAN_INSTALLER_GUI`, `LB_BOOTAPPEND_INSTALL`) and rebranded by `base/hooks/binary/0010-brand-installer.hook.binary` (installer initrd) and `0020-brand-disk-info.hook.binary` (medium label). Decision record: `docs/decisions/010-core-installer-debian-installer-live.md`.

## Remote Access (SSH)

No SSH server ships (ADR-012). To reach an installed core system remotely:

```
sudo apt install openssh-server
sudo ufw allow OpenSSH
```

Installing the package generates fresh host keys and starts `ssh.service`; the firewall drops the connection until you allow it.

## Target Use Cases

- Minimal base for server builds (add your stack post-install)
- Container seed image (build leaner images on top)
- Netboot / PXE target
- ISO for headless embedded / VM deployments
- Starting point for testing and CI pipelines

## Build Command

```bash
./scripts/build/build.sh shopno-os-core
```

Output: `shopno-os-1.0-core-none-amd64-<YYYYMMDD>.iso`

## Package Lists

| File                           | Contents                                                     |
| ------------------------------ | ------------------------------------------------------------ |
| `shopno-os-core.list.chroot`       | Required CLI packages — always included                      |
| `shopno-os-core-tools.list.chroot` | Convenience tools — included by default, can be omitted for minimal builds |

## Hooks

| Hook                              | Stage  | Purpose                                                      |
| --------------------------------- | ------ | ------------------------------------------------------------ |
| `0010-core-hardening.hook.chroot` | chroot | Disable unused services, enable fail2ban/ufw/rsyslog/timesyncd (build fails if one is missing), enable UFW on boot, harden sysctl |
