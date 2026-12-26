# afo-update

APT-based update policy, history, and recovery hooks for All For One.

Policy (binding): Debian maintains the kernel, base system, KDE Plasma,
drivers, firmware, applications, and security updates. AFO must not fork,
patch, rebuild, replace, or shadow Debian packages. AFO maintains only
AFO-original components and configuration. This directory therefore contains
**no package sources, no patched Debian packages, and no custom APT
repository** — only AFO-original tooling that inspects or coordinates
Debian's own upgrade mechanism.

## Contents

- `afo-branding-update` — the GitHub branding/assets channel. Fetches
  AFO-original branding, assets, themes, wallpapers, login/boot theming,
  AFO apps and AFO config from
  https://github.com/bbbbbb12331314141414141/aio (branch `main`, source
  subdir `all-for-one-source(1)`, recorded in
  `/etc/afo/branding-update.conf`) and applies them only to an allowlist of
  AFO-owned paths, with backup/rollback; auto-applies on startup/every 6h
  without prompting (Adrian, 2026-12-26; opt out in Settings).
  `check`/`dry-run` are read-only; nothing fetched is executed; APT sources
  and Debian packages are never touched. The repo is unsigned — HTTPS +
  allowlist + standing auto-apply policy, not cryptographic signing. See
  `docs/development/AFO_BRAND_UPDATES.md`.
- `afo-upgrade-preflight` — read-only pre-flight checks run **before** a
  Debian release upgrade (trixie → forky → future stable). It never performs
  an upgrade and never modifies APT sources or package state; it only
  reports pass/fail per check and exits non-zero when the system is not
  ready. Python 3, stdlib only.

## Usage

```sh
# Text report on stdout, exit 0 only if every check passes.
system/afo-update/afo-upgrade-preflight

# JSON report, also written to a file.
system/afo-update/afo-upgrade-preflight --json --report /tmp/preflight.json

# Point at a different release (defaults: current trixie, target forky).
system/afo-update/afo-upgrade-preflight --release trixie --target forky
```

## Checks

| Check | What it verifies |
|---|---|
| `disk-space` | ≥ 10 GiB free on `/` (configurable with `--min-free-gb`); ≥ 200 MiB free on `/boot` when it is a separate filesystem |
| `apt-sources` | APT sources are codename-pinned (`trixie`, `trixie-updates`, `trixie-security`) — `stable`/`testing`/mixed codenames fail; third-party repos warn |
| `packages-held` | No packages on hold (`dpkg --get-selections`) |
| `packages-broken` | `dpkg --audit` clean, no half-configured/unpacked packages (`dpkg -l`) |
| `network` | `deb.debian.org` and `security.debian.org` reachable |
| `afo-inventory` | `/etc/afo-release` identifies the system as AFO and `/var/lib/afo/owned-files.txt` inventories the AFO-owned paths |
| `power` | On AC power, or a VM / desktop with no battery |
| `snapshot` | Package-state snapshot (`/var/lib/afo/upgrade/snapshot/`: `dpkg-selections.txt`, `apt-sources`, `afo-owned-files.txt`) and a backup-point marker (`/var/lib/afo/upgrade/backup-point.txt`) exist |

## What this tool does NOT do

- It does not upgrade anything. The upgrade itself is a manual,
  operator-driven `apt full-upgrade` after the sources are switched — see
  `docs/development/UPGRADE_PATH.md`.
- It does not create the snapshot or the backup point; it only verifies
  they exist. Create them first (see the upgrade-path doc).
- `afo-upgrade-preflight` does not touch the GitHub branding channel;
  `afo-branding-update` does not touch APT. The lanes stay separate — see
  `docs/development/AFO_BRAND_UPDATES.md`.

## Tests

```sh
python3 -m unittest tests.test_upgrade_preflight -v
```

The tests inject faked `dpkg`/`apt` output and temporary directories; they
never run a live release upgrade and never touch the host's APT state.

- `afo-update` — prototype AFO Update on top of APT (Milestone 4):
  `check`/`list` parse an `apt-get -s upgrade` simulation and classify
  the `trixie-security` lane, `history` shows the JSONL history log,
  `apply` is dry-run by default and the prototype refuses real
  application (needs the afo-daemon polkit path + proven snapshot
  hook). Never adds sources, never auto-reboots; rollback limits are
  stated in its output. Tests: `tests/test_afo_update.py`.
- `afo-owned-files` — generates `/var/lib/afo/owned-files.txt` content
  (AFO-original paths only, `--root` scans an installed root, read-only
  unless `--output`). Calamares wiring note (proposed, not wired):
  `docs/development/AFO_OWNED_FILES.md`. Tests:
  `tests/test_afo_owned_files.py`.
