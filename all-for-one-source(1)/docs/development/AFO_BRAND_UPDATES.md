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
- Apply requires explicit approval (`--yes` or typing `yes`), backs up
  every replaced file under `/var/lib/afo/branding-update/backups/`,
  replaces files atomically, rolls back on failure, and records
  repo/branch/subdir/commit in `/var/lib/afo/branding-update/state.json`.
- No silent auto-apply, ever. `check`/`dry-run` change nothing.

## Prompt-first auto-check + notification (2026-12-25, Adrian)

Adrian: auto-update branding on a branding change, prompt the user in
a notification (can be disabled in Settings), same for other assets
like code, so users do not have to install a clean ISO each update.

Implemented for the next release:

- `afo-branding-check.timer` (systemd **user** timer, globally
  enabled by the 0220 hook): first check 10 min after boot/login,
  then every 6 hours, randomized delay, persistent catch-up.
- It runs `afo-branding-update check-notify` as the logged-in user:
  silent when nothing changed, offline (NetworkManager state), or
  disabled; on a branding/code/assets change it sends a desktop
  notification (`notify-send`, Debian `libnotify-bin`) with
  **Apply update / Dismiss** actions.
- Apply is explicit user consent from the notification, then still
  requires admin approval via `pkexec afo-branding-update apply
  --yes`, reusing the allowlist/backup/rollback path. Dismiss is
  remembered per update (commit/fingerprint in
  `~/.local/state/afo/branding-update.json`) so it does not nag
  again for the same update; a newer update prompts again.
- Settings: AFO Settings > Updates shows auto-check/notification
  state, last check, and available count (real `afo-branding-update
  status`), with toggles that write the per-user preference file
  `~/.config/afo/branding-update.conf` (`auto_check`, `notify`)
  through `afo-branding-update set-pref`, plus Check now / Apply.
  System defaults in `/etc/afo/branding-update.conf` are
  `auto_check=yes`, `notify=yes`; the repo source stays
  system-controlled (user config cannot redirect it).
- Coverage is the existing allowlist: branding, themes, wallpapers,
  login/boot theming, AFO apps and their code (`/usr/share/afo/`,
  `/usr/lib/afo/` launchers, `afo-*` tools/units/desktop files,
  AFO config). Debian packages remain Debian APT only. The updater
  still never updates itself, the daemon, or polkit policy through
  this channel; those change only with a new image/package.
- Honest limits: notification/apply not yet exercised live in a
  Plasma session on the image; ARM64 launcher binaries still skip
  on non-amd64 (rebuild from source there).

## Verification limits (honest)

The repository is **unsigned**. Verification is HTTPS transport + the path
allowlist + explicit user approval — not cryptographic signing, not
checksums from a trusted key. Anyone who can push to that repo can change
AFO branding/apps on systems whose users approve an apply. Signing remains
future work if Adrian wants it.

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
