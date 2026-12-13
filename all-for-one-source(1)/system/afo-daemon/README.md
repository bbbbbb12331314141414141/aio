# afo-daemon (prototype)

Design + prototype core for the narrow polkit-mediated D-Bus service.
See `docs/development/AFO_DAEMON.md` for the API, privilege model, and
what a real D-Bus binding still needs. Nothing here serves D-Bus or
performs a privileged operation yet. Phase D/E wiring installs these
files into the image (`/usr/lib/afo/afo-daemon/`, unit in
`/etc/systemd/system/`, policy in `/usr/share/polkit-1/actions/`) with
the unit shipped **disabled** -- no enablement anywhere -- until a
real binding and the `afo-daemon` system user exist.

- `afo_daemon.py` — dispatch-table core with per-action polkit policy
  checks (injected authorizer, fail-closed), argument validation,
  audit log, dry-run plans. Running it prints the API table as JSON.
- `afo-daemon` — launcher (`exec python3 .../afo_daemon.py`); prints
  the prototype API table, serves nothing.
- `afo-daemon.service` — prototype sandboxed unit (dedicated
  `afo-daemon` user, never root), shipped disabled. Do not enable
  until a binding exists.
- `org.allforone.daemon.policy` — polkit actions, `auth_admin` for
  any/inactive/active on every privileged method.

Tests: `tests/test_afo_daemon.py`.
