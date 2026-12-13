# All For One — in-place release upgrade path

Status: plan and preflight tooling only. No release upgrade has been run or
tested yet. This document describes the intended path for moving an
installed AFO system from one Debian stable release to the next
(trixie → forky → future stable) **without reinstalling**.

Binding policy: Debian maintains the kernel, base system, KDE Plasma,
drivers, firmware, applications, and security updates. AFO must not fork,
patch, rebuild, replace, or shadow Debian packages. AFO maintains only
AFO-original components and configuration. The upgrade below is therefore
Debian's own release-upgrade mechanism (`apt full-upgrade` after switching
APT sources), coordinated — never replaced — by AFO tooling.

## Timeline (verified against public Debian release information)

| Release | Debian | Status as of 2026-12-11 |
|---|---|---|
| Trixie | 13 | Current stable since 2025-08-09. Regular security support ends **2028-08-09**; LTS ends **2030-06-30**. This is what AFO 0.1 installs. |
| Forky | 14 | Currently `testing`. Expected ~2027; **no release date has been set**. AFO must not upgrade to Forky before Debian releases it as stable. |
| Duke | 15 | Named as the release after Forky. No dates. |

AFO follows Debian stable, one release at a time. There is no supported
path that skips a stable release (trixie → duke directly), and there is no
supported path through `testing`/`unstable` on a production install.

## 1. Repository strategy: codename-pinned, never suite-pinned

### What AFO ships

Installed AFO systems carry APT sources pinned to the **codename** of the
release they run, in both classic `.list` and deb822 `.sources` form:

```text
deb http://deb.debian.org/debian trixie main contrib non-free-firmware
deb http://deb.debian.org/debian trixie-updates main contrib non-free-firmware
deb http://security.debian.org/debian-security trixie-security main contrib non-free-firmware
```

(Verified against the image build: `build/amd64/live-build/auto/config`
uses `--distribution trixie` with `--archive-areas "main contrib
non-free-firmware"`, `--updates true`, `--security true`.)

Allowed suites for a release codename `X` are exactly:

- `X` — the release itself
- `X-updates` — stable updates
- `X-security` — security updates
- `X-backports` — backports, if AFO ever enables them

### Why codenames, not suites

Suite names (`stable`, `testing`, `oldstable`, `unstable`) are moving
targets: `stable` means trixie today and forky the day Debian releases
Forky. A system pinned to `stable` would silently start pulling the next
release on the next `apt update` — with no preflight, no snapshot, no
backup point, and no chance to re-apply AFO branding first. That is an
uncontrolled upgrade, and AFO forbids it.

Codename pinning makes an upgrade an explicit, deliberate act: nothing
changes until an operator (or an AFO upgrade assistant acting on the
operator's approval) edits the sources from `trixie` to `forky`, and the
preflight tool refuses to pass while the sources are suite-pinned or mix
codenames. `system/afo-update/afo-upgrade-preflight` enforces this
(`apt-sources` check).

### How the system detects a new stable

AFO does **not** watch the `stable` suite, and does not auto-upgrade.
Detection is deliberate and external to APT:

1. Debian announces the new stable release (release notes, `debian-announce`).
   The AFO project records the new codename and its release notes in the
   project tracker before any user-facing prompt exists.
2. The AFO updater (future work) compares the codename in
   `/etc/afo-release` / the codename pinned in the APT sources against the
   latest stable codename published by the project. A mismatch is reported
   to the user as "a new Debian stable is available — upgrade when ready",
   never applied silently.
3. The user starts the upgrade explicitly. Only then are the sources
   rewritten — codename to codename, `trixie` → `forky` — by the upgrade
   procedure in §4, and only after the preflight in §3 passes.

Until Debian releases Forky as stable, any prompt or tooling that offers a
Forky upgrade is wrong, and preflight must not be run against Forky sources
on a trixie system.

## 2. What must be preserved across an upgrade

A release upgrade replaces Debian-owned files wholesale. Everything AFO
owns must survive it, either because it lives outside Debian-managed paths
or because it is inventoried and re-applied afterwards.

### AFO-owned paths (authoritative list: `/var/lib/afo/owned-files.txt`)

The inventory file is the source of truth; the preflight tool fails if it
is missing. The paths below are the ones verified in the AFO 0.1 tree —
the inventory must contain at least these:

| Path | What it is |
|---|---|
| `/etc/afo-release` | AFO identity (`ID=afo`, version). Preflight fails if it is missing or does not say `ID=afo`. |
| `/etc/sddm.conf.d/10-afo.conf` | SDDM login-screen selection of the AFO theme |
| `/usr/share/sddm/themes/afo/` | AFO SDDM theme |
| `/usr/share/wallpapers/afo/` | AFO wallpapers |
| `/usr/share/grub/themes/afo/` and `/etc/default/grub` (`GRUB_THEME=...`) | AFO GRUB theme |
| `/usr/share/plymouth/themes/afo/` | AFO Plymouth boot splash |
| `/etc/xdg/kdeglobals` and `/etc/skel/.config/kdeglobals` | Plasma desktop defaults for all users and for new users |
| AFO-original apps and their data under `/usr/share/afo-*`, `/usr/lib/afo/`, `/etc/afo/` (as they land) | Welcome Center, Store, file manager, AFO Shield, `afo-info`, future `afo-*` tools |
| `/var/lib/afo/` | AFO state: the owned-files inventory, upgrade snapshots, backup-point markers |
| `/etc/apt/sources.list`, `/etc/apt/sources.list.d/` | APT sources themselves (backed up into the snapshot; rewritten codename-to-codename during the upgrade) |
| `/home/*` | User data. Never touched by the upgrade; preserved by the reinstall-recovery path in §3 as well. |

### What gets re-applied after the upgrade

Some AFO configuration is **re-applied**, not merely preserved, because the
upgrade can overwrite or reset it:

1. **Desktop defaults** — `/etc/xdg/kdeglobals` and the SDDM/GRUB/Plymouth
   theme selections are re-checked and, if a Debian package overwrote them
   or the new Plasma version changed a default, restored from the snapshot
   copy. Plasma 6 major-version changes are the main risk here; a new
   Plasma may rename or drop a setting, so re-application is verified by
   the post-upgrade checklist (§5), not assumed.
2. **AFO branding assets** — wallpapers, SDDM/GRUB/Plymouth themes are
   verified present and re-installed from the GitHub branding channel if
   any file is missing (§6). The branding channel runs **after** the APT
   upgrade completes and is verified — never during it.
3. **AFO-original apps** — `afo-info`, AFO Shield, Welcome Center, Store
   and friends are AFO code, not Debian packages. If the upgrade removes or
   breaks one (for example a Python or Qt library it depended on changed
   ABI), it is re-installed/rebuilt from the AFO source of record and
   re-tested before the system is declared healthy.
4. **`/etc/afo-release`** — updated to the new AFO version string for the
   new base (the AFO version, not the Debian version, is what changes here;
   the Debian codename is recorded alongside it).
5. **APT sources** — rewritten to the new codename and its `-updates` /
   `-security` suites, then `apt update` must show only the new codename.

Anything in `/etc` that is Debian-owned and was locally modified is
Debian's `dpkg` conffile flow: the operator reviews each conffile prompt
during the upgrade. AFO does not auto-answer conffile prompts.

## 3. Pre-upgrade safeguards

### Step 1 — Run the preflight

```sh
system/afo-update/afo-upgrade-preflight --json --report /tmp/preflight.json
```

All eight checks must pass (warnings reviewed). The checks are:

| Check | Threshold / rule | Why |
|---|---|---|
| `disk-space` | ≥ **10 GiB** free on `/`; ≥ 200 MiB free on `/boot` if separate | A release upgrade downloads several GiB of `.deb` files, dpkg needs roughly as much again to unpack, and the kernel/initramfs rebuild plus logs need headroom. 10 GiB leaves margin and room for the snapshot. |
| `apt-sources` | Codename-pinned and consistent (see §1) | Prevents an uncontrolled or mixed-release upgrade. |
| `packages-held` | No held packages | A held package can block or split the upgrade. |
| `packages-broken` | `dpkg --audit` clean; no half-configured/unpacked packages; no pending `dpkg` configure | A broken package state before the upgrade becomes a broken system after it. |
| `network` | `deb.debian.org` and `security.debian.org` reachable | The upgrade cannot download packages otherwise. |
| `afo-inventory` | `/etc/afo-release` present with `ID=afo`; `/var/lib/afo/owned-files.txt` present and non-empty | Without the inventory the upgrade cannot tell AFO files from Debian files. |
| `power` | On AC power (or a VM / desktop with no battery) | A power loss mid-upgrade can leave the system half-upgraded. |
| `snapshot` | Snapshot and backup point exist (below) | Without a known-good state there is nothing to recover from. |

The tool is read-only: it never upgrades, never modifies sources, never
touches package state. It only writes its own report file when `--report`
is given.

### Step 2 — Package-state snapshot

Create `/var/lib/afo/upgrade/snapshot/` containing:

- `dpkg-selections.txt` — `dpkg --get-selections > ...` (the full package
  selection state, so the exact package set can be restored or compared).
- `apt-sources/` — copies of `/etc/apt/sources.list` and
  `/etc/apt/sources.list.d/` as they were before the switch.
- `afo-owned-files.txt` — a copy of the AFO inventory at upgrade time.

(The snapshot is created by the operator or a future
`afo-upgrade-snapshot` helper. Preflight only verifies it exists; it does
not create it.)

### Step 3 — Backup / snapshot point

Before the upgrade, take a real backup or system snapshot and record it in
`/var/lib/afo/upgrade/backup-point.txt` (date, method, location). Acceptable
forms, in order of preference:

1. A full filesystem snapshot (btrfs/LVM snapshot, or a VM snapshot) of
   the root filesystem — the only form that can restore the system in
   place quickly.
2. A full disk image (e.g. Clonezilla) stored on external media.
3. At minimum, a backup of `/home` plus `/etc` plus the package-state
   snapshot from Step 2, stored off the machine.

Preflight fails if the backup-point marker is missing. A snapshot of the
package list alone is **not** a backup.

### Rollback — read this honestly

**A failed in-place Debian release upgrade has no guaranteed automatic
rollback.** APT/`dpkg` do not keep a transactional "undo" for a release
upgrade: once packages have been unpacked and configured, there is no
single command that returns the system to the previous release. Downgrading
individual packages is unsupported by Debian and frequently impossible
because the old versions are no longer in the new release's repositories
and because configuration and data formats may already have migrated.

So the rollback plan is not "press undo". It is:

1. **If the upgrade fails before packages are unpacked** (preflight
   failure, source error, download failure): stop. The system is still on
   the old release. Fix the cause, re-run preflight, try again.
2. **If the upgrade fails mid-way but the system still boots:** do not
   improvise. Record the exact error, try `apt --fix-broken install` and
   `dpkg --configure -a` once, and if that does not complete the upgrade
   cleanly, stop and restore from the Step 3 snapshot/image instead of
   continuing to force packages.
3. **If the system does not boot, or the package state is unrecoverable:**
   recover from live media. Boot the AFO live ISO, reinstall, and
   **preserve `/home`** (install into the existing root partition without
   formatting `/home`, or restore `/home` from the backup). Then restore
   the package selection from the snapshot
   (`dpkg --set-selections < dpkg-selections.txt` followed by
   `apt-get dselect-upgrade` — on the **old** release's sources, i.e. a
   reinstall of the pre-upgrade system, not a shortcut back from the new
   release), restore `/etc` selectively from the backup (never blindly —
   conffiles belong to the release they came from), and re-apply AFO
   branding from the GitHub channel (§6).

The snapshot and backup point exist precisely because there is no
automatic rollback. Do not start an upgrade without them.

## 4. The upgrade itself (operator-driven, not automated yet)

Until an AFO upgrade assistant exists, the upgrade is a manual procedure
performed by the operator after preflight passes:

1. Confirm the target is a released Debian stable (see §1). Do not upgrade
   to a testing release.
2. Update the current release fully first (`apt update && apt full-upgrade`
   on trixie) and reboot if a new kernel landed.
3. Edit the APT sources codename-to-codename (`trixie` → `forky`,
   including `-updates` and `-security`), or use Debian's documented
   `sed`-based switch from the release notes for that release.
4. `apt update`, then `apt full-upgrade`. Read the release notes first:
   every Debian release ships upgrade notes with release-specific steps
   (removed packages, renamed packages, manual interventions) that override
   any generic procedure here.
5. Answer conffile prompts deliberately; keep local AFO configuration where
   prompted.
6. Reboot.

No AFO tool currently performs these steps, and no tool may perform them
without the operator's explicit approval for that upgrade.

## 5. Post-upgrade health verification checklist

Do not declare the upgrade done until every item passes:

- [ ] System boots to the SDDM login screen with the AFO theme, no
      emergency shell, no failed boot units (`systemctl --failed` empty).
- [ ] Plasma 6 Wayland session starts; desktop, panel, and wallpaper are
      the AFO defaults (`/etc/xdg/kdeglobals` intact).
- [ ] `apt update` shows only the new codename (`forky`, `forky-updates`,
      `forky-security`); `apt full-upgrade` reports nothing to do.
- [ ] `dpkg --audit` is clean; no held or half-configured packages.
- [ ] Kernel is the new release's kernel (`uname -r`); firmware loads
      (no missing-firmware warnings for the machine's hardware).
- [ ] Network works (wired and Wi-Fi as applicable); firewall and AFO
      Shield report their real status.
- [ ] AFO branding present: wallpaper, SDDM theme, GRUB theme, Plymouth
      splash, `/etc/afo-release` updated to the new AFO version.
- [ ] AFO-original apps launch: Welcome Center, Store, file manager,
      `afo-info` (run it and confirm it reports the new base).
- [ ] User applications open (browser, LibreOffice, VLC, VS Code as
      installed) and `/home` data is intact.
- [ ] A new package-state snapshot is taken for the new release (repeat
      §3 Step 2 against the upgraded system) so the next upgrade has a
      known-good state.
- [ ] Reboot once more and confirm the system comes up clean a second time.

If any item fails, treat it as an upgrade failure and follow the rollback
path in §3 — do not paper over it by reinstalling random packages.

## 6. The GitHub branding channel stays separate from the APT upgrade

AFO has two update channels and they must stay separate (see
`docs/development/AFO_BRAND_UPDATES.md`):

| Channel | Covers | Source |
|---|---|---|
| GitHub | AFO branding, themes, wallpapers, login/boot theming, brand assets, AFO app code and configuration | AFO GitHub repository `bbbbbb12331314141414141/aio` (public, empty, branch `main`; chosen 2026-12-11 — push on hold at Adrian's choice, so no branding updates flow from it yet) |
| Debian APT | All system packages, applications, desktop environment, environment updates | `trixie` / `forky` (+ `-updates`, `-security`) |

Rules for the upgrade:

- The GitHub channel **never** handles apps, software, or environment
  updates, and **never** touches APT sources or Debian packages.
- The APT release upgrade **never** pulls branding or AFO code. It only
  moves Debian packages from one stable release to the next.
- Branding re-application (§2) happens **after** the APT upgrade is
  complete and has passed the §5 checklist. If the branding channel has a
  newer theme/app version for the new base, it is applied then, versioned,
  verifiable, and user-approved — never as part of the `apt full-upgrade`.
- If the GitHub channel is unavailable during an upgrade, the upgrade still
  proceeds: the AFO files already on disk (and in the snapshot) are what
  get preserved. Branding is re-applied when the channel is available
  again.

## Open questions (for later work)

- The operator-facing upgrade assistant that runs preflight, switches
  sources, and drives `apt full-upgrade` with approval at each step.
- The `afo-upgrade-snapshot` helper that creates the §3 snapshot and
  backup-point marker.
- How the system learns the new stable codename (project-published value
  vs. querying Debian) without ever trusting the `stable` suite name.
- Plasma major-version migration notes for the trixie → forky step, once
  Forky freezes and its Plasma version is known.
- Whether AFO offers the upgrade in-place at all for the first release
  jump, or recommends reinstall-from-live-media for 0.1-era systems.

## Forky status check — 2026-12-12

Checked 2026-12-12: Debian Forky (14) is still the `testing` release.
No freeze date has been announced (freeze TBA) and no release date is
set, so the trixie → forky in-place upgrade test (ROADMAP Milestone 4)
is **not** forced now: there is no frozen Forky to upgrade to, and AFO
must not upgrade production installs to a testing release. Trixie
remains the current stable and the only supported AFO base. Re-check
when Debian announces the Forky freeze; the QEMU upgrade test runs
after freeze, against the frozen package set, with preflight +
snapshot + backup point in place (§3).
