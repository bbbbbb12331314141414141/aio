# Support lifetime, security updates, and system health — All For One

Recorded 2026-12-11. Pillar 3 (long-term maintenance and support) of the
All For One future-proofing work.

Binding policy, restated: **Debian maintains the kernel, base system, KDE
Plasma, drivers, firmware packaging, applications, and security updates.**
AFO must not fork, patch, rebuild, replace, or shadow Debian packages. AFO
maintains only AFO-original components and configuration. Everything in this
document follows that rule: every package named here is a stock Debian
package, and every AFO-owned file is a new file under AFO's own paths, never
an edit to a Debian-owned conffile.

All package names below were verified against Debian 13 (trixie) on
`packages.debian.org` on 2026-12-11. The build host is Ubuntu, so local
`apt-cache` output was not used for Debian package names.

## 1. Support-lifetime timeline (AFO on Debian 13 "Trixie")

AFO 0.1 is built on Debian 13 "Trixie", released 2025-08-09. Installed
systems track `trixie`, `trixie-updates`, and `trixie-security`. AFO's
support lifetime is bounded by Debian's lifetime for Trixie, not by anything
AFO invents. Dates below are from the official Debian release information
(`debian.org/releases/trixie/`, checked 2026-12-11).

| Milestone | Date | What it means |
|---|---|---|
| Trixie released | 2025-08-09 | Baseline. AFO 0.1 is built on this release. |
| Regular support ends | **2028-08-09** | The Debian Security Team stops issuing security updates for Trixie. Point releases stop. This is the hard deadline for AFO. |
| LTS begins | 2028-08-09 | The Debian LTS team takes over security support for a reduced set of architectures/packages. |
| LTS ends | **2030-06-30** | All free security support for Trixie ends. A system still on Trixie after this date receives no security fixes at all. |

### What "support" means at each stage

- **Regular support (now → 2028-08-09).** Full support. The Debian
  Security Team issues security updates for the whole archive
  (`trixie-security`); point releases (13.x) bundle bug fixes
  (`trixie-updates`); all AFO-supported architectures (AMD64, ARM64) are
  covered. This is the only stage in which a new AFO release should be
  based on Trixie.
- **LTS (2028-08-09 → 2030-06-30).** Reduced support. The LTS team covers
  a subset of packages on a subset of architectures (the exact Trixie LTS
  architecture list is still to be determined by Debian; AMD64 and ARM64
  were both LTS architectures for Bookworm, but that is not a promise for
  Trixie). Some packages stop receiving fixes; some fixes arrive later.
  During LTS, AFO on Trixie is in "keep existing users safe while they
  migrate" mode — no new AFO-on-Trixie features, only migration help.
- **After LTS (from 2030-06-30).** No free support. Paid Extended LTS
  (ELTS, via Freexian, to 2035-06-30) exists for a subset of packages, but
  AFO does not rely on it and does not recommend it as a plan: ELTS covers
  only sponsored packages, has no kernel support, and is a commercial
  service, not part of Debian. AFO treats 2030-06-30 as end of life.

### What happens at each EOL date

- **At 2028-08-09 (regular support ends):** `trixie-security` stops
  receiving updates from the Security Team. An AFO system that has not
  moved stays installable and keeps working, but newly disclosed
  vulnerabilities in the full archive stop being fixed. AFO must already
  have shipped its next-stable-based release before this date (see the
  migration rule below).
- **At 2030-06-30 (LTS ends):** even LTS security updates stop. Any system
  still on Trixie is unsupported. AFO's position is that such a system must
  be treated as untrusted on a network: it should be migrated or taken
  offline.

### The migration rule (binding)

> **AFO must move to the next Debian stable before regular support ends.**
> Concretely: the AFO release based on the next stable (Debian 14 "Forky",
> currently testing) must be shipped, and the in-place upgrade path
> (Trixie → Forky) tested, **before 2028-08-09** — with a target of at
> least 6 months' margin, i.e. a Forky-based AFO release by **2028-02-09**,
> so users have time to upgrade. AFO never asks users to ride out LTS as
> the plan; LTS exists only as a safety net for users who upgrade late.

`system/afo-recovery/afo-health` reports the support window on every run
(days until 2028-08-09 and until 2030-06-30, and the current phase), so the
deadline is visible on the system itself rather than only in this document.

## 2. Security update flow

### What is installed

| Package (Debian trixie, verified) | Role |
|---|---|
| `unattended-upgrades` | Downloads and installs security upgrades automatically. This is the backend for the `APT::Periodic::Unattended-Upgrade` option. |
| `apt-listchanges` (proposed) | Shows what changed (changelog/NEWS entries) for upgraded packages, so the user can review what an update did. |
| `needrestart` (proposed) | Detects daemons — and the kernel — that need a restart after library upgrades, so the user is told a reboot is needed instead of silently running old code. |
| `apt` (already in image) | The package manager itself; `apt-daily.timer` / `apt-daily-upgrade.timer` (shipped by `apt`) drive the periodic runs. |

**Manifest status (2026-12-11): `unattended-upgrades` is NOT in any image
manifest yet.** Neither are `apt-listchanges` or `needrestart`. Adding them
is a manifest change for a later build pass — this document records the
requirement; it does not make the change. (`btrfs-progs` is already in the
image; see §3.)

### Configuration approach (AFO config only, no Debian conffile edits)

AFO configures automatic security updates with its own APT drop-in files
under `/etc/apt/apt.conf.d/`, never by editing a file owned by a Debian
package:

- `/etc/apt/apt.conf.d/20afo-auto-upgrades` — enables the periodic runs:
  `APT::Periodic::Update-Package-Lists "1";` and
  `APT::Periodic::Unattended-Upgrade "1";`. AFO sets these explicitly in
  its own file so behaviour does not depend on the defaults shipped by any
  package.
- `/etc/apt/apt.conf.d/51afo-unattended-upgrades` — pins the policy:
  `Unattended-Upgrade::Origins-Pattern` limited to the security origin
  only (`origin=Debian,codename=${distro_codename},label=Debian-Security`),
  `Unattended-Upgrade::Automatic-Reboot "false"` (AFO never reboots the
  user's machine unattended — see below), and
  `Unattended-Upgrade::Remove-Unused-Dependencies "true"`.
- The `unattended-upgrades` package's own default
  `50unattended-upgrades` already includes the security origin; the AFO
  drop-in exists to make the restriction explicit and to keep AFO policy
  in AFO-owned files.

### Update cadence

- **APT package lists:** refreshed daily (`apt-daily.timer`).
- **Security upgrades:** installed daily by `unattended-upgrades`
  (driven by `apt-daily-upgrade.timer`), as soon as they appear in
  `trixie-security`.
- **Non-security updates** (`trixie`, `trixie-updates`, point-release
  content): **not** auto-installed. They appear in AFO Update /
  Plasma Discover for the user to review and apply. This is deliberate:
  security fixes are time-critical and low-risk; feature and bug-fix
  updates can change behaviour and deserve a user decision.
- **Kernel updates:** security kernel updates are installed automatically
  like any other security update, but the new kernel only takes effect
  after a reboot, which is never forced (see below).

### How the user is notified

- AFO has no local mail service, so `unattended-upgrades` mail reports
  are off; there is no MTA in the image and none is added for this.
- Instead, notification goes through the desktop: AFO Update surfaces
  the unattended-upgrades log (`/var/log/unattended-upgrades/`) status —
  last run, what was installed, any errors — and Plasma Discover shows
  pending non-security updates.
- When `needrestart` reports that a reboot is required (new kernel, or a
  service still running old libraries), AFO Update shows a persistent
  "reboot required" notice. The user reboots when they choose; nothing
  reboots the machine for them.

### What is deliberately NOT auto-updated

- Non-security Debian updates (`trixie`, `trixie-updates`): user applies
  them via AFO Update / Discover.
- Flatpak applications: updated through the AFO Store / Discover on the
  user's schedule, not silently in the background.
- Snap applications: likewise user-scheduled (snap refresh behaviour is
  the snap system's own; AFO does not change it).
- AFO's own branding/config/apps from the GitHub channel: **never**
  auto-applied; always user-approved (see §4).
- The Debian release itself (Trixie → Forky): never automatic. A release
  upgrade is a deliberate, user-initiated migration with a backup taken
  first (§3).

## 3. System health: disk, backup, and recovery

### Disk

- `afo-health` (§5, `system/afo-recovery/afo-health`) reports disk usage
  for `/` (and `/home` when it is a separate mount) with thresholds:
  **warning at 80% used, critical at 90% used**. These thresholds are the
  AFO policy, not a Debian default.
- What AFO does: warns the user (AFO Update / health report) and, on
  Btrfs installs, reports snapshot space separately so snapshots are not
  mistaken for user data.
- What the user must do: free space or grow the disk. AFO never deletes
  user data automatically.

### Backup — what AFO provides vs what the user must do

AFO provides the tools; **the user must set up and run backups**. A
snapshot is not a backup, and AFO says so plainly: a Btrfs snapshot on the
same disk does not survive disk failure, theft, or a destructive command
that touches the whole filesystem.

| Layer | Tool (Debian trixie, verified) | Status |
|---|---|---|
| User-data backup (GUI) | `deja-dup` 45.2-3 (backed by `duplicity`, encrypted, local or remote targets) | Proposed manifest addition — not in the image yet. The recommended default for user data (`/home`). |
| User-data backup (CLI) | `rsync` 3.5.0 | Proposed manifest addition — not in the image yet. For scripted/external-drive copies. |
| System snapshots (Btrfs only) | `btrfs-progs` (already in the image) + `snapper` 0.10.6 / `timeshift` 24.06.6 | `btrfs-progs` is in the image. `snapper` and `timeshift` are proposed additions, not yet in the image. Snapshots roll back bad updates; they are not backups. |

- **Where user data lives:** user data is `/home/<user>` (documents,
  pictures, music, application data, browser profiles). System state is
  `/etc` (configuration) and the package database. A backup must cover
  `/home` at minimum; `/etc` is recommended so a reinstall can be
  reconfigured.
- **Backup marker convention:** a successful backup run records a marker
  file at `/var/lib/afo/backup-marker` (system backups) or
  `~/.local/share/afo/backup-marker` (per-user backups). The marker's
  first line is the completion time in ISO 8601 (e.g.
  `2026-12-11T10:00:00+00:00`); later lines are free-form notes (tool
  used, target). `afo-health` reads the newest marker and reports the
  age of the last recorded backup — or reports honestly that **no backup
  has been recorded** if no marker exists. The marker writer (a
  `deja-dup` post-backup hook / backup helper) is not implemented yet;
  until it exists, a health report will truthfully say no backup point is
  recorded, and that is the correct answer, not a bug.
- **What the user must do:** choose a backup target that is not the same
  disk (external drive, network location), run the first backup, and
  check occasionally that restores work. AFO cannot verify a backup the
  user never makes.

### Recovery via live media

- **Live media is the recovery tool.** Every AFO live image doubles as
  rescue media: boot it, and the installed system is accessible for
  repair (mount, `chroot`, reinstall GRUB, restore files from a backup).
- **Btrfs installs:** if snapshots exist (`snapper`/`timeshift`), roll
  back to the pre-update snapshot from the bootloader or live media.
  Snapshot tooling only exists on Btrfs installs; ext4 installs have no
  snapshot rollback and rely on backups.
- **If the system will not boot:** boot live media → back up `/home` from
  the live session first → then repair or reinstall. Reinstalling never
  deletes `/home` if the user keeps a separate home partition and does not
  format it; the installer must confirm destructive actions (see
  `docs/architecture/TECHNICAL_SPECIFICATION.md` §8).
- **LUKS-encrypted installs:** the user needs their passphrase (and, if
  set, recovery key) — AFO cannot recover an encrypted disk without it,
  by design. The installer gives LUKS2 recovery-key guidance at install
  time.
- **What AFO does not provide (yet):** no A/B transactional system
  images. That is a later design option, not an Alpha promise (see
  `docs/architecture/TECHNICAL_SPECIFICATION.md` §8).

## 4. AFO's own components: versioning, updates, deprecation

This section covers only AFO-original components — AFO apps (AFO Shield,
AFO Store, AFO Welcome, AFO Files, AFO Settings, …), AFO branding/themes,
and AFO configuration. Debian packages are never versioned or updated
through this channel.

### Versioning scheme

- **AFO release version:** the whole OS release, in `/etc/afo-release`
  (`VERSION_ID`, currently `0.1`). This is the version users quote.
- **AFO apps:** Semantic Versioning `MAJOR.MINOR.PATCH`
  (e.g. `afo-shield 1.2.0`). MAJOR changes only on incompatible behaviour
  or config-format changes; MINOR adds features; PATCH fixes bugs.
- **Branding / theme / configuration bundles:** calendar versioning
  `YYYY.MM` (e.g. `2026.12`), because they are dated drops, not
  APIs. A patch within a month is `YYYY.MM.N`.
- **Where versions live:** each AFO component records its version in a
  plain-text `version` file under its own directory
  (`/usr/share/afo/<component>/version`, or `/etc/afo-release` for the OS
  itself). `afo-health` reads these files and reports what is present;
  a component with no version file is reported as `unknown`, never
  guessed.

### How AFO components update (GitHub channel)

The channel split is defined in `docs/development/AFO_BRAND_UPDATES.md`
and restated here:

- AFO branding, themes, wallpapers, login/boot theming, brand assets,
  AFO app code, and AFO configuration update via the AFO GitHub
  repository (`bbbbbb12331314141414141/aio`, public, default branch
  `main` — chosen 2026-12-11; currently empty, push on hold at Adrian's
  choice). **That channel must never handle apps, software, or
  environment updates** — those stay on Debian APT.
- There is no custom APT repository for system packages. GitHub-delivered
  updates are versioned, verifiable, and **user-approved before they
  apply**. The exact verification mechanism (signing, checksums, tags) is
  still an open question in `AFO_BRAND_UPDATES.md` and must be decided
  before any updater is built — this document does not invent one.
- A GitHub-channel update may only write AFO-owned files. It must never
  write a file owned by a Debian package, never add or replace a Debian
  package, and never touch `/etc/apt/sources.list*`.
- Rollback: a branding/config update that regresses is reverted by
  re-applying the previous bundle version from the channel; system
  rollback (bad Debian update) is handled by Btrfs snapshots (§3), not
  by the GitHub channel.

### Deprecation policy for AFO components

When an AFO-original component is to be removed or replaced:

1. **Notice period:** at least **6 months** (or one AFO release, whichever
   is longer) between announcing the deprecation and removing the
   component. The announcement appears in the release notes, in AFO
   Update, and in the component itself where it has a UI.
2. **Migration path:** the deprecation notice must name what replaces the
   component (or state explicitly that nothing replaces it and why), and
   give concrete steps to move user data/settings across. A component
   holding user data is never removed before its export/migration path
   is tested.
3. **Removal criteria:** a component may be removed only when (a) the
   notice period has elapsed, (b) the migration path exists and is
   tested, and (c) no supported AFO release still depends on it. Security
   issues are the one exception to the notice period: a component with an
   unfixable security flaw may be disabled immediately, with the notice
   published at the same time.
4. **What is never silently removed:** anything that holds user data or
   user settings, and anything another AFO component depends on, without
   the migration path in (2).

## 5. `afo-health` — the system health check

`system/afo-recovery/afo-health` is a read-only health check. It modifies
nothing and installs nothing. See `system/afo-recovery/README.md`.

- **Disk usage** for `/` (and `/home` if separate): warning ≥ 80%,
  critical ≥ 90%.
- **Pending security updates:** count of upgradable packages, and how many
  of them come from `trixie-security`, read from APT data when readable;
  honestly `unknown` when APT data is absent or unreadable.
- **Support window:** days until 2028-08-09 (regular support end) and
  2030-06-30 (LTS end), and the current phase (`regular`, `lts`, or
  `ended`).
- **AFO component versions:** every version file found under
  `/usr/share/afo/` plus `/etc/afo-release`.
- **Backup-point status:** newest backup marker (§3), or an honest
  "no backup point recorded".
- **Output:** human-readable text by default, `--json` for scripting.
- **Exit code:** `0` all OK; `1` warning (disk warning, pending security
  updates, LTS phase, or no backup recorded); `2` critical (disk
  critical, or support fully ended).

## 6. Open items / limits

- `unattended-upgrades`, `apt-listchanges`, `needrestart`, `deja-dup`,
  `rsync`, `snapper`, `timeshift` are **not in the image manifests yet**.
  They are recorded here as required/proposed additions; the manifest
  change belongs to a later build pass.
- The backup-marker writer (hook that creates `/var/lib/afo/backup-marker`
  after a successful backup) is not implemented; until it is, health
  reports will correctly say no backup is recorded.
- The GitHub-channel updater and its verification mechanism do not exist
  yet (`AFO_BRAND_UPDATES.md` open questions). Nothing in this document
  authorises building them.
- The Trixie → Forky upgrade path and the Forky-based AFO release are
  future work; the deadline rule in §1 is the commitment, not the work.
- The Trixie LTS architecture list is still to be determined by Debian;
  this document does not assume ARM64 will be LTS-covered.
- `afo-health` has not been run on an AFO image; it was tested with
  faked inputs on the build host (see `tests/test_system_health.py`).
  Pending-update counting depends on readable APT data and will report
  `unknown` on a system where that data is absent.

## Related docs

- `docs/development/AFO_BRAND_UPDATES.md` — GitHub vs APT channel split.
- `docs/architecture/TECHNICAL_SPECIFICATION.md` §8 — installer, updates,
  recovery; §10 — security model.
- `system/afo-recovery/README.md` — `afo-health` usage.
- `docs/security/` — AFO Shield (ClamAV + firewalld) documentation.
