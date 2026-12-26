# AFO brand updates — implemented

Implemented 2026-12-12 at Adrian's direction: "relink the source in the iso
for updates on branding assets non debian managed apps etc to
https://github.com/bbbbbb12331314141414141/aio/all-for-one-source(1)".

## The source recorded in the image

`/etc/afo/branding-update.conf`:

```
repo_url=https://github.com/bbbbbb12331314141414141/aio
branch=main
source_subdir=all-for-one-source(1)
```

Repo layout quirk, stated plainly: the extracted source tree lives in the
subdirectory `all-for-one-source(1)/` of the `aio` repo (parentheses are
part of the name), and the repo root also holds `all-for-one-source.zip`
and `all-for-one-source(1).zip`. The updater reads only the subdirectory;
the zips are ignored. If the tree is ever moved to the repo root, set
`source_subdir=.` in the config — no code change needed.

## The two lanes (non-negotiable)

| Channel | Covers | Source |
|---|---|---|
| GitHub (`afo-branding-update`) | AFO branding, assets, themes, wallpapers, login/boot theming, AFO-original apps (Welcome/Store/Files/Settings/AFO Shield), AFO configuration | github.com/bbbbbb12331314141414141/aio, `main`, `all-for-one-source(1)/` |
| Debian APT | All packages, Debian-managed apps, desktop environment, system and environment updates | `trixie`, `trixie-updates`, `trixie-security` |

## The tool

`afo-branding-update` (`/usr/local/bin/`, source
`system/afo-update/afo-branding-update`, Python 3 stdlib only; `git` and
`ca-certificates` are already in the image from Debian):

```sh
afo-branding-update check     # fetch + report, read-only
afo-branding-update dry-run   # fetch + list every change, read-only
sudo afo-branding-update apply   # asks for explicit approval, then applies
```

It shallow-clones the repo over HTTPS, records the fetched commit, and
syncs only `build/common/includes.chroot/` from the source subdir onto an
explicit allowlist of AFO-owned destination paths (`/usr/share/afo/`,
`/usr/lib/afo/`, AFO wallpaper/SDDM/Plymouth/GRUB/Look-and-Feel themes,
`afo-*` desktop files/icons/units/tools, AFO desktop defaults, etc.).

Guards:

- Never adds/changes APT sources; never installs/removes Debian packages.
  `etc/apt/` payload files are rejected by the allowlist.
- Never writes outside the allowlist; never shadows Debian-owned files.
- Never executes anything fetched (no scripts, no hooks).
- Rejects path traversal and symlinks that escape the destination root.
- AMD64 launcher binaries install only on amd64; on other architectures
  they are skipped with a "rebuild from source" note.
- The updater never updates itself through this channel.
- Phase D/E paths: `usr/local/bin/afo-update`, `afo-owned-files` and
  `afo-upgrade-snapshot` are covered by the `usr/local/bin/afo-`
  allow prefix, and `usr/share/afo/LICENSE.md` / `SECURITY.md` by
  `usr/share/afo/`. The daemon and polkit paths are **explicitly
  rejected** (`DENY_PREFIXES`/`DENY_FILES` in the tool, checked before
  the allowlist): `usr/lib/afo/afo-daemon/`,
  `etc/systemd/system/afo-daemon.service`, and everything under
  `usr/share/polkit-1/` (both `org.allforone.policy` and
  `org.allforone.daemon.policy`). Reason: this channel is unsigned,
  and replacing the future privileged daemon or weakening a polkit
  policy (e.g. `allow_any=yes`) through it would be a
  privilege-escalation path. Those files change only with a new
  image/package, never through the GitHub branding channel.
- Manual apply requires explicit approval (`--yes` or typing `yes`);
  the startup/periodic auto-apply below is Adrian's standing policy
  (2026-12-26) and needs no per-update prompt. Either way apply backs
  up every replaced file under `/var/lib/afo/branding-update/backups/`,
  replaces files atomically, rolls back on failure, and records
  repo/branch/subdir/commit in `/var/lib/afo/branding-update/state.json`.
- `check`/`dry-run` change nothing.

## Auto-apply on startup + notification (2026-12-25/26, Adrian)

Adrian: auto-update branding on a branding change, same for other
assets like code/applications, so users do not have to install a
clean ISO each update; checked upon startup, skips if offline;
auto-apply without prompting (2026-12-26), disableable in Settings.

Implemented for the next release:

- `afo-branding-startup.service` (systemd **user** service,
  globally enabled by the 0220 hook, `WantedBy=
  graphical-session.target`): branding/code/assets/applications
  are **checked upon startup/login**. `check-notify --startup`
  waits a bounded 120 s for the network (Wi-Fi often associates
  after login; NetworkManager state via `nmcli`), then **skips
  silently if still offline** — the skip is recorded as
  `last_skip` in the state file and shown by
  `afo-branding-update status`. Unknown connectivity (no
  NetworkManager) never blocks the check.
- `afo-branding-check.timer` (systemd **user** timer, globally
  enabled by the 0220 hook): repeats the check every 6 hours with
  the **same auto-apply policy** (consistency; long sessions and
  offline-at-login boots still get updated), randomized delay,
  persistent catch-up.
- Both run `afo-branding-update check-notify` as the logged-in
  user: silent when nothing changed, offline, or disabled. On a
  change the update **auto-applies without prompting** through
  the fixed, no-argument privileged helper
  `/usr/libexec/afo-branding-autoapply` (polkit action
  `org.allforone.branding-update.autoapply`, `allow_active=yes`
  for that exact path only, so no password prompt; inactive/any
  sessions still need `auth_admin`). The helper always runs
  `afo-branding-update apply --yes` with the system config, so
  arbitrary updater arguments (`--source-dir`/`--root`) can never
  reach root through it. Apply reuses the
  allowlist/backup/rollback path; failure rolls back, is logged
  in state (`last_error`, `last_auto_apply_failed`) and the
  journal, and the update stays marked available.
- After a successful auto-apply a completion notification
  ("All For One updated") is sent unless notifications are
  disabled. No approval prompt is shown.
- Opt out in AFO Settings > Updates (real
  `afo-branding-update status`/`set-pref`, per-user
  `~/.config/afo/branding-update.conf`): `auto_check=no` disables
  checking entirely, `auto_apply=no` restores the Apply/Dismiss
  prompt (dismiss remembered per update), `notify=no` silences
  notifications (auto-apply still happens silently). System
  defaults in `/etc/afo/branding-update.conf` are
  `auto_check=yes`, `auto_apply=yes`, `notify=yes`; the repo
  source stays system-controlled (user config cannot redirect it).
- Coverage is the existing allowlist: branding, themes, wallpapers,
  login/boot theming, AFO apps and their code (`/usr/share/afo/`,
  `/usr/lib/afo/` launchers, `afo-*` tools/desktop files, AFO
  config). Debian packages remain Debian APT only. Trust root is
  excluded from the channel: the updater itself, the auto-apply
  helper, its config, its trigger units, the daemon, and polkit
  policy change only with a new image/package.
- Honest limits: startup auto-apply/notification not yet
  exercised live in a Plasma session on the image; ARM64 launcher
  binaries still skip on non-amd64 (rebuild from source there).

## Verification limits (honest)

The repository is **unsigned**. Verification is HTTPS transport + the path
allowlist + Adrian's standing auto-apply policy — not cryptographic
signing, not checksums from a trusted key. Anyone who can push to that
repo can change AFO branding/apps on systems with auto-apply enabled
(the default), within the allowlist and outside the excluded trust
root. Signing remains future work if Adrian wants it.

## Related docs

- `artwork/ASSET_MANIFEST.md` — what is AFO-original vs Debian-managed.
- `docs/desktop/AFO_BRAND.md` — the shared design system.
- `system/afo-update/README.md` — tool inventory and lane rules.

## Login-failure audit (2026-12-25, Adrian)

Adrian: audit where the login screen paints but the login fails.
Path audited: SDDM greeter -> PAM (pam_systemd optional in stock
common-session) -> plasmax11 session (Exec=/usr/bin/startplasma-x11,
kwin_x11 present) -> user session (dbus, XDG_RUNTIME_DIR under
/run/user/<uid>). Guards in afo-target-verify section 2b, run at
install time, with regression tests
(tests/installation/test_target_verify.py LoginFailureAuditTest):

- plasmax11 session file missing or Exec not executable: install
  fails loudly instead of shipping a greeter that loops.
- Remembered session (state.conf) naming a missing session:
  reset to plasmax11.
- Live autologin (User=user) left after live user removal:
  stripped.
- Expired shadow aging: warned. Shell not in /etc/shells: warned.
- /etc/default/keyboard forced 0644 (layout persistence readable).
- AccountsService dirs 0755; /run 0755 for pam_systemd runtime dir.
- Pre-existing: home created/chowned/0700, shell executable,
  password hash present, /tmp 1777, / 0755, machine-id 0644,
  sddm home ownership, autologin-off installer choice.

Honest limit: clean install -> greeter -> login -> desktop on the
new ISO is unproven until Adrian's VMware retest.
