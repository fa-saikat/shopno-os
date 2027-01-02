# Self-hosted runner — recovery runbook

Disposable Debian VM on local libvirt that registers itself as a
GitHub Actions runner. Proved dead-and-reborn via destroy/apply
(T5). All commands run from this directory unless noted.

## Prereqs

- `terraform` (1.5+), `jq`, `libvirt` system daemon, user in the
  `kvm` and `libvirt` groups, `/dev/kvm` present (hardware
  virtualization on in firmware). Nested KVM on, or the boot gate
  inside the runner falls back to slow TCG emulation.
- `gh`, logged in with admin on the repo: the script fetches the
  runner registration token (1 h expiry). Or set
  `TF_VAR_github_token` yourself:
  `gh api --method POST /repos/fa-saikat/shopno-os/actions/runners/registration-token --jq '.token'`

## Create a runner

```bash
./create-runner.sh             # iso-builder-prod, production labels
./create-runner.sh --canary    # iso-builder-canary, label iso-builder-canary
./create-runner.sh --plan      # show what would happen, change nothing
```

The script reads the host (CPU threads, RAM, storage pools, KVM),
suggests a size, and asks for each setting:

| Setting | Floor | Ceiling | Suggested |
|---|---|---|---|
| vCPUs | 2 | host threads | threads - 2, at most 8 |
| Memory | 8 GiB | host RAM - 4 GiB | free RAM - 2, at most 16 |
| Disk | 60 GiB | pool free space - 1 | 60 |
| Storage pool | — | active pools only | most free space |

It refuses values outside those limits, a name another VM already
uses, and a host without `/dev/kvm`. It warns (and asks) when memory
is above what's free right now, when the VM would get nearly every
CPU thread, or when a non-production name carries the `iso-builder`
label. Flags skip the questions: `--vcpu 6 --memory 12 --disk 80
--pool disks-dir --yes`. `variables.tf` enforces the same floors when
terraform is run directly.

Each VM gets its own terraform workspace, named after it, and its
settings are saved to `runners/<name>.tfvars.json` (gitignored,
host-specific, no secrets). terraform prints its plan and asks before
applying; the script never auto-approves.

The network `shopno-runner` is shared by every runner and lives
outside terraform (`network.xml`), so destroying one runner never
takes it from another. The script creates it when missing.

## Prove it (all three, every time)

```bash
virsh --connect qemu:///system list
gh api repos/fa-saikat/shopno-os/actions/runners \
  --jq '.runners[] | {name, status, labels: [.labels[].name]}'
terraform workspace select <name> && terraform plan -var-file=runners/<name>.tfvars.json
```

Expect: the domain running; the runner `online` with its labels
(plus the automatic `Linux,X64`). The plan isn't empty: a fresh or
missing token changes the rendered cloud-init, so the seed resources
show changes. Anything that touches the boot disk deserves a second
look.
On the guest, `cloud-init status --long` reports `done`, and
`dpkg-query -W live-build` plus `apt-mark showhold` show the pinned,
held live-build.

## Canary: prove a new runner next to the current one

1. `./create-runner.sh --canary`. It registers with the label
   `iso-builder-canary` and not `iso-builder`, so jobs from `dev`
   and PRs keep going to the current runner.
2. On a branch (no PR), point `runs-on` in `build-iso.yml` at
   `[self-hosted, linux, iso-builder-canary]` and push it. Then run
   each profile on it:
   `gh workflow run build-iso.yml --ref <branch> -f profile=shopno-os-gaming-xfce`
3. Cut over once it's proven: give the canary the `iso-builder`
   label (Settings -> Actions -> Runners, or re-create it with
   `--labels`), shut the old VM down, and merge the workflow change.
   Keep the old VM, shut off, until you're sure. Starting it again is
   the rollback.

## Resize

Run `./create-runner.sh --name <name>` again with new values; it
offers the saved ones. Read terraform's plan: "update in-place" keeps
the VM, "must be replaced" rebuilds it and its disk. Without
terraform, on a shut-off VM:
`virsh setvcpus <name> N --config --maximum`, `virsh setvcpus <name> N --config`,
`virsh setmaxmem <name> NG --config`, `virsh setmem <name> NG --config`.
That leaves terraform's state behind, so the next apply puts back the
saved size unless you update `runners/<name>.tfvars.json` too.

## Move the pin

The pinned live-build lives in `toolchain.json`: cloud-init installs
and holds it, and `build-iso.yml` fails any build where the runner
doesn't match (ADR-011).

1. Find the new `.deb` on snapshot.debian.org and record its URL and
   sha256 (`https://snapshot.debian.org/mr/file/<sha1>/info` gives
   the `first_seen` timestamp for the URL).
2. Edit `toolchain.json` (version with its `1:` epoch, URL, sha256).
3. Update the runner: rebuild it with `create-runner.sh`, or on the
   live VM:
   ```bash
   sudo apt-mark unhold live-build
   sudo apt-get install --allow-downgrades ./live-build_<version>_all.deb
   sudo apt-mark hold live-build
   ```
4. Merge. Until the runner matches the file, every ISO build fails at
   "Check pinned toolchain", which is intended.

## Reach the guest

```bash
virsh --connect qemu:///system domifaddr <name>
ssh -i ~/.ssh/gh builder@<lease-ip>
```

No `virsh console`: the 0.9 provider cannot express a pty serial
without a hardcoded host path, so this domain ships VNC only.
Guest eyes without SSH: QEMU screendump
(`virsh qemu-monitor-command ... --hmp "screendump /tmp/x.ppm"`)
or the qemu-agent channel
(`virsh qemu-agent-command ... '{"execute":"guest-ping"}'`).
Stale DHCP leases linger — always match the lease MAC against
`virsh domiflist` before trusting an address.

## Destroy

```bash
./create-runner.sh --destroy --name <name>
```

Only runners this script created (saved settings plus a workspace that
manages the VM). terraform lists what it removes and asks. The
network and other runners stay, and so does the GitHub registration:
remove it under Settings -> Actions -> Runners.

The original `shopno-iso-builder` (T5) has no terraform state left,
so neither terraform nor this script can change or destroy it. Retire
it by hand with virsh once a replacement is proven. Since the #181
cutover the production runner is `iso-builder-prod`, the script's
default name; its GitHub registration was removed, so the old VM can't
take jobs even if started.

## Gotchas learned (T3)

- AppArmor emits a per-domain profile with no `.files` list for
  this layout, silently denying every disk open. The domain sets
  `sec_label = [{ type = "none" }]`, matching this host's existing
  domains (none carry a seclabel).
- The cloud-init seed volume must omit `target.format` (provider
  auto-detects iso). A forced `qcow2` makes the seed unreadable;
  forcing `raw` trips a provider read-back bug.
- `network_config` must match `driver: virtio_net` (the kernel
  name, not the virtio model string), or the guest gets no DHCP.
- cloud-init runs once per `instance-id`. main.tf derives it from
  the seed (template plus non-secret inputs), so a seed change gets a
  new id by itself. It used to be bumped by hand.
- Root-owned leftovers: `build-iso.yml` cleans `build/` at the end of
  every job, but a job killed mid-build (crash, power loss, shutdown)
  never reaches that step, and every later checkout then fails on the
  root-owned tree (EACCES, #177). cloud-init installs a job-started
  hook (`/usr/local/sbin/shopno-runner-job-started.sh`, registered in
  the runner's `.env`) that removes root-owned entries under `build/`
  before each job. It unmounts leftover chroot mounts first, refuses
  to delete while any remain, and uses `rm --one-file-system`. Its
  output shows in the job's "Set up runner" step.
- Runner version: cloud-init installs the **latest** actions/runner
  release at creation time (`/usr/local/sbin/shopno-install-runner`),
  sha256-checked against GitHub's asset digest and the SHA in the
  release notes; the runner updates itself after that. It used to be
  pinned (v2.337.0), and GitHub stops queueing jobs to a runner that
  hasn't updated within 30 days of a newer release: a fresh VM on the
  old pin sat online and idle with jobs queued. Creation needs
  `api.github.com` reachable; a failed install shows in
  `cloud-init status --long` and the runner never registers.
- `svc.sh install/start` resolve relative to CWD — `cd` into the
  runner dir first or they die with "Must run from runner root".
- Headless: `APT::Install-Recommends "false"` keeps
  `qemu-system-x86` from dragging a GTK stack along.
- Token never enters git: `TF_VAR_github_token` env only. The
  rendered `user_data` is marked sensitive, so plans print it as
  `(sensitive value)`, but workspace state (`terraform.tfstate.d/`,
  gitignored) holds it in clear text.

## T5 record (cutover + rebirth)

- Destroy: 2026-10-01, 6 resources removed, virsh clean.
- Rebirth minutes later: 6 added, runner online in 6 min,
  service born with kvm groups, plan exit 0 (no changes).
- Proof run 36845248152 (PR #85): desktop SUCCESS Oct 1
  (package 1822, boot PASSED, uploaded); core rebuilt Oct 4
  after a root-owned workspace blocked checkout — package
  PASSED (784), boot PASSED with the KVM line, upload red
  solely on artifact quota (`CreateArtifact: quota has been
  hit`), which is environmental per policy, not a verdict.
- T4 probes: 36822999141 (green, TCG — stale groups),
  36826135264 (green, KVM). Core 23 min, +8 GB per build.
- Operator notes: wipe root-owned `build/` between jobs until
  T6 automates post-job cleanup; always match lease MAC to
  `domiflist`; `git`+`rsync` are declared runner deps since
  no-recommends exposed their absence (exit 127).
