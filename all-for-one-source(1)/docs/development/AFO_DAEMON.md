# afo-daemon — design (Milestone 4)

Status: **design + prototype core only, wired into the image disabled.**
`system/afo-daemon/afo_daemon.py` is a transport-independent dispatch
core with tests (`tests/test_afo_daemon.py`). Phase D/E wiring installs
the prototype into the image source: code + launcher under
`/usr/lib/afo/afo-daemon/`, `afo-daemon.service` in
`/etc/systemd/system/`, and `org.allforone.daemon.policy` in
`/usr/share/polkit-1/actions/` (alongside, not replacing,
`org.allforone.policy`). **The unit ships disabled** -- no
`multi-user.target.wants` symlink, no hook or Calamares enablement --
because nothing serves D-Bus yet and the `afo-daemon` system user does
not exist; **no privileged operation is performed by the prototype**
(privileged handlers return a dry-run plan). The branding-update
channel explicitly rejects the daemon and polkit paths (see
`docs/development/AFO_BRAND_UPDATES.md`): they change only with a new
image/package, never via the unsigned GitHub channel. This document
states what a real binding still needs.

Binding policy: Debian maintains the kernel, base system, KDE Plasma,
drivers, firmware, applications and security updates. AFO must not fork,
patch, rebuild, replace or shadow Debian packages. The daemon therefore
exposes no generic "run command", "write file", "install package" or
"edit APT sources" method; privileged methods delegate to existing
narrow AFO tools (`afo-update`, `afo-branding-update`,
`afo-upgrade-snapshot`) whose own allowlists/policy still apply.

## API (fixed allowlist)

Bus name `org.allforone.Daemon`, object `/org/allforone/Daemon`,
interface `org.allforone.Daemon1`. The method set is closed: unknown
methods are refused, and adding a method requires a code change, a
polkit action (if privileged), a policy-file entry and tests — in that
order of review.

| Method | Auth | polkit action | Effect (real binding) |
|---|---|---|---|
| `GetStatus` | none (read-only) | — | System/Shield/failed-unit status from read-only probes (`afo-info` data). |
| `CheckUpdates` | none (read-only) | — | Pending updates from an `apt-get -s` simulation via `afo-update check`. |
| `ApplySecurityUpdates(confirm)` | `auth_admin` | `org.allforone.daemon.apply-security-updates` | `afo-update` security-lane apply. Never adds sources, never auto-reboots. |
| `ApplyBrandingUpdate(confirm)` | `auth_admin` | `org.allforone.daemon.apply-branding-update` | `afo-branding-update apply` (allowlisted AFO-owned paths, backup/rollback, never executes downloads). |
| `RestartUnit(unit)` | `auth_admin` | `org.allforone.daemon.restart-unit` | Restart one unit from a compiled-in allowlist (`afo-firewall`, `firewalld`, `afo-shield-onaccess`, `clamav-daemon`, `afo-shield-freshclam.timer`). Arbitrary units are refused even for admins. |
| `CreateSnapshot(label)` | `auth_admin` | `org.allforone.daemon.create-snapshot` | `afo-upgrade-snapshot create` (honest refusal when `/` is not btrfs). |

Rules every method follows:

- **Authorization is per method/per action.** Approval for one action
  never authorizes another. The core fails closed: no authorizer, an
  authorizer error, or anything other than an explicit `True` denies.
- **`auth_admin` everywhere privileged** — `allow_any`,
  `allow_inactive` and `allow_active` are all `auth_admin` in the
  `.policy` file. No `yes`, no `auth_self`: a desktop user session must
  not silently gain system mutation, and inactive/remote sessions get
  no weaker path.
- **Explicit confirmation argument** (`confirm=true`) on apply methods,
  so a stray D-Bus call cannot trigger an update even with a cached
  polkit authorization; the UI must show what will happen first.
- **Strict argument validation**: exact argument sets, allowlisted unit
  names, bounded label charset. No paths, shell strings, package names
  or URLs are accepted from callers.
- **Audit log** entry per privileged attempt (method, action, caller
  unique name/uid, approved or not). A real binding must also log to
  the journal.
- **Honest unknowns**: read-only probes that cannot determine state
  report `"unknown"`, never a fabricated value.

## Privilege model / least privilege

- Runs as a dedicated unprivileged system user `afo-daemon` (to be
  created by packaging via `sysusers.d`), **never root**. Authority for
  a specific operation comes from polkit `auth_admin` for that action,
  checked at call time — not from the daemon's own uid.
- Sandboxed unit (`afo-daemon.service`): `ProtectSystem=strict`,
  `ProtectHome=yes`, `PrivateTmp/PrivateDevices/PrivateNetwork=yes`,
  empty `CapabilityBoundingSet`, `NoNewPrivileges=yes`,
  `MemoryDenyWriteExecute=yes`, write access only to `/var/lib/afo`
  (state/history). No network: APT and the branding channel fetch, the
  daemon does not.
- Known tension to resolve in the real binding: an unprivileged,
  sandboxed daemon cannot itself restart units or run APT. Options, in
  preference order: (1) delegate to systemd/polkit-mediated mechanisms
  (e.g. `systemctl` via `org.freedesktop.systemd1` with its own polkit
  check, so two independent authorizations apply); (2) a tiny separate
  privileged helper per operation, invoked only after the daemon's
  polkit check, with its own sandbox. **Not** acceptable: running the
  whole daemon as root, or a setuid generic executor. Until this is
  decided and tested, privileged methods stay dry-run plans.

## What a real D-Bus binding still needs (not done)

1. A D-Bus library choice available as a Debian package in trixie
   (e.g. `python3-dbus`/`python3-gi` Gio, or a QtDBus implementation if
   the daemon moves to Qt) — no vendored/forked packages.
2. System-bus activation file (`org.allforone.Daemon.service` in
   `/usr/share/dbus-1/system-services/`) + bus policy
   (`/usr/share/dbus-1/system.d/`) allowing only the `afo-daemon` user
   to own the name, and method-call access for local users (polkit
   still gates privileged methods).
3. Caller identity from the bus: unique name + credentials via
   `GetConnectionCredentials` (uid/pidfd), passed to polkit
   `CheckAuthorization` as the subject — never a caller-supplied uid.
   Handle caller disconnect / pid reuse (pidfd subject where supported).
4. polkit integration with `AllowUserInteraction` only when the caller
   has an agent; map polkit results/errors to D-Bus errors without
   leaking internals.
5. The privilege-delegation decision above, implemented per method.
6. Packaging: `afo-daemon` system user (sysusers.d, not done yet) and
   bus files. Unit/policy/code are now installed to their system paths
   by the Phase D/E image wiring with `ExecStart=` pointing at the real
   launcher `/usr/lib/afo/afo-daemon/afo-daemon`; the enablement
   decision stands -- not auto-enabled until the binding is tested.
7. Live tests on an installed AFO system: auth prompt shown/denied/
   approved paths, inactive-session behaviour, audit/journal records,
   and refusal of non-allowlisted units/methods. None of this has run
   on a live system yet.

## Prototype core

`system/afo-daemon/afo_daemon.py` implements the dispatch table, policy
checks (injected authorizer), argument validation, audit log and
dry-run plans, with `tests/test_afo_daemon.py` covering: unknown-method
refusal, fail-closed authorization (missing/erroring/denying
authorizer), per-action separation, confirm requirement, unit
allowlist, label validation, and unknown-probe honesty. Running it
prints the API table as JSON; it does not connect to any bus.
