# All For One — Future-proofing

Date: 2026-12-11. Status: design complete; mechanisms implemented in source
and tested; **nothing here has been proven on a live AFO image or by a real
release upgrade**. No image build was started for this work, and no package
manifest was edited — manifest additions are recorded as wiring steps.

AFO's future-proofing rests on one rule that the rest of the project already
follows: **Debian maintains the system; AFO maintains only its own original
components and configuration.** Every mechanism below is either a
Debian-maintained package or an AFO-original script/config. Nothing forks,
patches, rebuilds, replaces, or shadows a Debian package.

## The three pillars

| Pillar | Design doc | Implemented mechanism |
|---|---|---|
| Debian release upgrades | `docs/development/UPGRADE_PATH.md` | `system/afo-update/afo-upgrade-preflight` |
| Hardware support | `docs/hardware/HARDWARE_STRATEGY.md` | `system/afo-hardware/afo-hardware-report` |
| Long-term maintenance | `docs/development/SUPPORT_LIFETIME.md` | `system/afo-recovery/afo-health` |

## Pillar 1 — Debian release upgrades (trixie → forky → future)

**Decision: codename-pinned APT sources, in-place upgrade, no silent
migration.** Installed systems track `trixie`, `trixie-updates`,
`trixie-security` — never the `stable` suite name. Because of that, a new
Debian stable release can never pull an AFO system forward by accident; the
move to Forky is a deliberate, operator-driven upgrade. Full procedure, the
AFO-owned paths that must survive (branding, SDDM/GRUB/Plymouth themes,
desktop defaults, `/var/lib/afo/`, `/home`), and the re-application order
are in `UPGRADE_PATH.md`.

**Safeguards, and one honest limit.** Before any upgrade,
`afo-upgrade-preflight` checks free disk (≥10 GiB on `/`, ≥200 MiB on a
separate `/boot`), codename-pinned sources, held/broken packages, pending
dpkg work, Debian mirror reachability, the AFO-owned-files inventory, power
state, and the presence of a package-state snapshot plus a backup point.
It is read-only: it never upgrades and never modifies sources. **There is
no automatic rollback for a failed in-place upgrade.** The recovery path is:
stop early if possible, one `apt --fix-broken install` / `dpkg
--configure -a` attempt, otherwise restore from snapshot or reinstall from
live media preserving `/home` and restoring the package snapshot. The
snapshot/backup-point convention is defined
(`/var/lib/afo/upgrade/snapshot/` + `/var/lib/afo/upgrade/backup-point.txt`)
but **no tool creates the snapshot yet** — preflight can only verify it
exists. A future `afo-upgrade-snapshot` helper is an open item.

**Channel separation.** The GitHub branding channel
(`bbbbbb12331314141414141/aio`, public, `main`, empty, push on hold at
Adrian's choice) covers AFO branding, code, and configuration only. It never
touches APT and only re-applies branding *after* an APT upgrade is verified.
See `docs/development/AFO_BRAND_UPDATES.md`.

**Timeline.** Trixie regular support ends 2028-08-09, LTS ends 2030-06-30.
Forky (Debian 14) is testing with no release date yet (expected ~2027);
Debian 15 is "Duke". AFO must not upgrade to Forky before Debian releases
it as stable, and must ship a Forky-based release plus a tested upgrade path
before 2028-08-09, targeting 6 months' margin (by 2028-02-09).

## Pillar 2 — Hardware support

**Decision: Debian kernel + Debian firmware only, no out-of-tree drivers.**
New hardware gets support through Debian kernel updates and Debian firmware
packages (including `non-free-firmware`), plus `fwupd`/LVFS for device
firmware. `trixie-backports` is **not** used by default: backports get no
Debian Security Advisories and are best-effort rebuilds. A backports package
is allowed only per-package, recorded, with an explicit `-t` target, for a
device class that cannot work on stable — re-evaluated at every point
release and from scratch at the Forky transition.

**If no Debian driver exists, AFO records the device as unsupported.**
No DKMS modules, no hand-copied vendor blobs, no third-party APT repos, no
promises. The record carries the PCI/USB IDs and a re-check trigger (next
Debian point release or next stable).

**Device enablement flow** (per class — Wi-Fi, GPU, printers, Bluetooth,
etc.): detect → identify the Debian driver/firmware package → install from
Debian → run the verification checklist → record the result. The flow and
per-class notes are in `HARDWARE_STRATEGY.md`.

**ARM64 stays per-profile, never general** (see
`docs/hardware/ARM64_SUPPORT.md`). Each profile records firmware, device
tree/ACPI requirements, kernel package, graphics driver, wireless firmware,
storage controller, installer path, and known limitations, and is reviewed
on a cadence defined in the strategy doc.

**Future architectures.** riscv64 is officially supported in trixie
(`linux-image-riscv64` 6.12.121-1 exists) — that is a Debian fact, not an
AFO commitment. Adding any future architecture requires a 7-step checklist
(port status, live-build, kernel, Calamares, hardware profile, QEMU +
real-hardware tests, release decision). None of it is started.

**Tool.** `afo-hardware-report` (read-only, stdlib only) reports arch,
kernel, CPU, GPU/network controllers, interfaces and drivers, fwupd device
firmware status (honestly "unavailable" when fwupd is absent), and
missing-firmware hints from the kernel log. It installs nothing.

## Pillar 3 — Long-term maintenance and support

**Security updates.** Daily automatic installation of **security updates
only**, via Debian's `unattended-upgrades` package (verified in trixie).
Non-security Debian updates, Flatpaks, Snaps, GitHub-channel branding, and
release upgrades are deliberately never automatic. The user is notified via
the update log/status surface; AFO has no local mail service, so there are
no email reports. **Wiring still needed:** `unattended-upgrades` is not in
any image manifest yet — it is a required addition for the next build, with
AFO policy in its own drop-ins (`20afo-auto-upgrades`,
`51afo-unattended-upgrades`), never edits to Debian conffiles, security
origin only, `Automatic-Reboot "false"`.

**Support window.** Trixie regular support to 2028-08-09, LTS to
2030-06-30. AFO does not rely on paid ELTS. The binding rule (also in
`SUPPORT_LIFETIME.md`): ship the next-stable release and a tested upgrade
path before regular support ends. Trixie LTS architecture coverage is still
TBD by Debian — the docs do not assume ARM64 LTS coverage.

**Backup and recovery.** Snapshots are not backups. AFO provides the
mechanisms (Btrfs snapshots where supported via `btrfs-progs`, already in
the manifests; proposed `deja-dup`/`rsync` for user data) but the user must
set up a backup to an off-disk target. Backup status is reported through a
marker convention (`/var/lib/afo/backup-marker` or
`~/.local/share/afo/backup-marker`, ISO-8601 first line). **The marker
writer is not implemented yet**, so health checks honestly report "no backup
point recorded" until it exists. Recovery is via live media; see
`SUPPORT_LIFETIME.md`.

Note on two similar paths: the upgrade backup point
(`/var/lib/afo/upgrade/backup-point.txt`) is a per-upgrade record created as
part of upgrade preparation; the backup marker above is the ongoing record
of the latest user backup. They are different records on purpose.

**AFO's own components.** AFO apps are SemVer (`MAJOR.MINOR.PATCH`);
branding/config bundles are calendar-versioned (`YYYY.MM`); versions are
read from `/etc/afo-release` + `/usr/share/afo/*/version`. They update via
the GitHub branding channel without touching Debian packages; the updater
and its verification mechanism do not exist yet (open question in
`AFO_BRAND_UPDATES.md`). Deprecation policy: ≥6-month notice, a named
migration path, and stated removal criteria — with an immediate-disable
exception for unfixable security flaws.

**Tool.** `afo-health` (read-only, stdlib only) reports disk usage with
thresholds, pending security-update counts, support-window status (days to
Trixie regular-support end and LTS end), AFO component versions present,
and backup-point status. Text + `--json`, exit 0/1/2. On a non-AFO host its
pending-update counts reflect that host's APT data, not Debian's.

## What is implemented vs planned

| Item | State |
|---|---|
| `afo-upgrade-preflight` (checks only, never upgrades) | Implemented, 26 tests |
| `afo-hardware-report` | Implemented, 20 tests |
| `afo-health` | Implemented, 32 tests |
| Upgrade path doc (trixie → forky) | Written, **procedure unproven — no release upgrade has ever been run** |
| Hardware strategy + ARM64 profiles | Written; profiles beyond QEMU virt are not yet recorded |
| Support-lifetime timeline + security flow | Written; `unattended-upgrades` not yet in any image |
| Snapshot-creation helper (`afo-upgrade-snapshot`) | Not implemented (convention defined only) |
| Backup-marker writer | Not implemented |
| GitHub branding-channel updater + verification | Not implemented (repo exists, push on hold) |
| Owned-files inventory (`/var/lib/afo/owned-files.txt`) | Not created yet — installer/future work must create and maintain it |
| Settings UI surface for upgrades/health | Not implemented (tools are CLI for now) |

## Manifest / wiring additions for the next build

Recorded only — no manifests were edited in this pass:

- **Required:** `unattended-upgrades` (security auto-update flow depends on
  it) + AFO apt.conf drop-ins.
- **Proposed:** `apt-listchanges`, `needrestart`, `deja-dup`, `rsync`,
  `snapper`, `timeshift`.
- **Install:** the three tools (`afo-upgrade-preflight`,
  `afo-hardware-report`, `afo-health`) plus their docs, enabled per
  `docs/development/SECURITY_WIRING.md` conventions for AFO units.
- **Do not add:** a `clamonacc`-style separate package for anything here;
  no new package is needed for the three tools (Python 3 stdlib only).

## Verification (2026-12-11)

- `make validate` passes (20 package manifests).
- `make test`: 15/15 scaffold tests pass; pillar suites: upgrade preflight
  26/26, hardware report 20/20, system health 32/32.
- All three tools smoke-tested on the build host and report real state
  honestly (preflight correctly fails on this non-AFO Ubuntu host: 6.5 GiB
  free, non-codename sources, no `/etc/afo-release`, no snapshot;
  hardware report reports fwupd absent and kernel log unavailable rather
  than inventing data; health reports no backup marker and no AFO
  components).
- Package names verified against Debian trixie via packages.debian.org and
  the trixie APT lists fetched by the AMD64 live-build run. Firmware and
  kernel versions quoted in the pillar docs are a 2026-12-11 snapshot and
  will move with point releases; package names are the stable contract.
- No `build/`, `artifacts/`, or manifest file was modified in this pass
  (manifest mtimes still 2026-12-10; the only recent `build/` writes are the
  squashfs files of the two image builds already running).
- **Not verified:** no live release upgrade was performed; no new hardware
  was tested; none of the three tools has run on an AFO image; fwupd JSON
  parsing has not been exercised against a real fwupd daemon; the
  pending-update security heuristic keys on "security" in the APT lists
  filename.

## Open risks

- The upgrade procedure is unproven until a VM test upgrade (trixie →
  forky) runs after Forky freezes.
- Plasma major-version migration notes cannot be written until Forky's
  Plasma version is known.
- The snapshot/backup-marker/inventory conventions exist only on paper
  until the creating tools land; until then the checks that depend on them
  will report "missing" on real systems.
- Backports exceptions, if ever used, need recording discipline or they
  silently erode the stable-security guarantee.
- Firmware/kernel version numbers in the docs will go stale with point
  releases; the package names are the contract, not the versions.
