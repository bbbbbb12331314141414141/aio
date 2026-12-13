#!/usr/bin/env python3
"""afo-daemon prototype core (Milestone 4) -- NOT a running D-Bus service.

This module is the transport-independent core designed in
docs/development/AFO_DAEMON.md: a fixed method dispatch table where every
method carries a polkit action id and an authorization requirement, and
dispatch refuses to run a privileged handler unless the injected
authorizer approved that exact action for that caller.

What this prototype deliberately does NOT do:
  * It does not connect to D-Bus, claim a bus name, or parse wire messages.
  * It does not call polkit itself; authorization is injected (tests fake
    it; a real binding must call polkit's CheckAuthorization for the
    caller's unique bus name / pidfd, never trusting a caller-supplied uid).
  * Handlers perform no privileged mutation. Read-only handlers report
    state via injected probes; privileged handlers validate arguments and
    return a dry-run plan describing what a real implementation would do.
    Nothing here runs apt, systemctl, or writes outside injected state.

Binding policy: Debian maintains kernel/base/KDE/drivers/firmware/apps/
security updates. No method here may fork/patch/shadow a Debian package,
add an APT source, or execute caller-supplied code/commands. Privileged
operations delegate to existing narrow tools (apt simulation/upgrade via
afo-update policy, afo-branding-update allowlist) -- never a generic
"run command" or "write file" method.

Python standard library only.
"""

import re
from dataclasses import dataclass, field

INTERFACE = "org.allforone.Daemon1"
BUS_NAME = "org.allforone.Daemon"
OBJECT_PATH = "/org/allforone/Daemon"

# Authorization levels. "none" = read-only, any local caller.
# "auth_admin" = polkit auth_admin (admin authentication, keep not cached
# beyond polkit's own auth_admin_keep window only where the .policy says).
AUTH_NONE = "none"
AUTH_ADMIN = "auth_admin"

_UNIT_RE = re.compile(r"^[A-Za-z0-9_.@-]+\.(service|timer|socket|mount|target)$")
# Only AFO/Debian units the daemon may ever act on. No arbitrary units.
ALLOWED_UNITS = frozenset({
    "afo-firewall.service", "firewalld.service",
    "afo-shield-onaccess.service", "clamav-daemon.service",
    "afo-shield-freshclam.timer",
})


class DaemonError(Exception):
    """Error with a D-Bus-style name a real binding would return."""

    def __init__(self, name, message):
        super().__init__(message)
        self.name = name
        self.message = message


def _invalid(message):
    return DaemonError("org.freedesktop.DBus.Error.InvalidArgs", message)


def _denied(action):
    return DaemonError(
        "org.freedesktop.DBus.Error.AccessDenied",
        "authorization denied or not obtained for %s" % action)


@dataclass(frozen=True)
class Method:
    name: str
    action_id: str          # polkit action id ("" for unauthenticated reads)
    auth: str               # AUTH_NONE | AUTH_ADMIN
    handler: object         # callable(daemon, caller, args) -> dict
    summary: str


@dataclass
class Caller:
    """Identity as a real binding must derive it from the bus (unique name
    + credentials from GetConnectionCredentials), never from arguments."""
    unique_name: str = ":1.0"
    uid: int = -1
    pid: int = -1


@dataclass
class AfoDaemon:
    """Dispatch core. ``authorizer(action_id, caller) -> bool`` and
    ``probes`` (read-only state callables) are injected."""
    authorizer: object = None
    probes: dict = field(default_factory=dict)
    audit_log: list = field(default_factory=list)

    def __post_init__(self):
        self.methods = {m.name: m for m in _METHODS}

    # ------------------------------------------------------------ dispatch
    def dispatch(self, method_name, caller, args=None):
        args = dict(args or {})
        method = self.methods.get(method_name)
        if method is None:
            raise DaemonError(
                "org.freedesktop.DBus.Error.UnknownMethod",
                "unknown method %r; the API is a fixed allowlist" % method_name)
        if method.auth != AUTH_NONE:
            # Fail closed: no authorizer, an authorizer error, or a
            # non-True answer all deny. The check is per-method/per-action;
            # approval for one action never authorizes another.
            approved = False
            if self.authorizer is not None:
                try:
                    approved = self.authorizer(method.action_id, caller) is True
                except Exception:
                    approved = False
            self.audit_log.append({
                "method": method.name, "action_id": method.action_id,
                "caller": caller.unique_name, "uid": caller.uid,
                "approved": approved})
            if not approved:
                raise _denied(method.action_id)
        return method.handler(self, caller, args)

    def introspect(self):
        """Method table for docs/tests (a real binding serves XML instead)."""
        return [{"interface": INTERFACE, "method": m.name,
                 "action_id": m.action_id or None, "auth": m.auth,
                 "summary": m.summary} for m in _METHODS]


# ------------------------------------------------------------- handlers
# Read-only handlers use injected probes; absent probe -> "unknown",
# never a fabricated value.

def _probe(daemon, key):
    probe = daemon.probes.get(key)
    if probe is None:
        return "unknown"
    try:
        return probe()
    except Exception:
        return "unknown"


def _get_status(daemon, caller, args):
    if args:
        raise _invalid("GetStatus takes no arguments")
    return {"status": _probe(daemon, "status"),
            "failed_units": _probe(daemon, "failed_units"),
            "security_posture": _probe(daemon, "security_posture")}


def _check_updates(daemon, caller, args):
    if args:
        raise _invalid("CheckUpdates takes no arguments")
    return {"updates": _probe(daemon, "updates"),
            "note": "read-only APT simulation result; applying updates is "
                    "ApplySecurityUpdates (auth_admin)"}


def _plan(action, detail):
    return {"dry_run": True, "performed": False, "action": action,
            "plan": detail,
            "note": "prototype core: a real binding executes this only "
                    "after polkit auth_admin and via the named narrow "
                    "tool; no mutation happened here"}


def _apply_security_updates(daemon, caller, args):
    if set(args) - {"confirm"}:
        raise _invalid("only optional boolean 'confirm' is accepted")
    if args.get("confirm") is not True:
        raise _invalid("confirm=true is required (explicit user approval)")
    return _plan("apply-security-updates",
                 "afo-update apply --security-only (Debian trixie-security "
                 "lane only; never adds sources, never auto-reboots, "
                 "records history, runs pre-update snapshot hook)")


def _apply_branding_update(daemon, caller, args):
    if set(args) - {"confirm"}:
        raise _invalid("only optional boolean 'confirm' is accepted")
    if args.get("confirm") is not True:
        raise _invalid("confirm=true is required (explicit user approval)")
    return _plan("apply-branding-update",
                 "afo-branding-update apply (allowlisted AFO-owned paths "
                 "only, backup/rollback, never executes downloads, never "
                 "touches APT/Debian packages)")


def _restart_unit(daemon, caller, args):
    if set(args) != {"unit"}:
        raise _invalid("exactly one argument 'unit' is required")
    unit = args["unit"]
    if not isinstance(unit, str) or not _UNIT_RE.match(unit) \
            or unit not in ALLOWED_UNITS:
        raise _invalid("unit %r is not in the daemon allowlist %s"
                       % (unit, sorted(ALLOWED_UNITS)))
    return _plan("restart-unit", "systemctl restart %s" % unit)


def _create_snapshot(daemon, caller, args):
    if set(args) - {"label"}:
        raise _invalid("only optional string 'label' is accepted")
    label = args.get("label", "manual")
    if not isinstance(label, str) or not re.match(r"^[A-Za-z0-9_-]{1,64}$", label):
        raise _invalid("label must match [A-Za-z0-9_-]{1,64}")
    return _plan("create-snapshot",
                 "afo-upgrade-snapshot create --label %s (refuses honestly "
                 "when / is not btrfs; writes backup marker)" % label)


_METHODS = (
    Method("GetStatus", "", AUTH_NONE, _get_status,
           "Read-only system/Shield/failed-unit status."),
    Method("CheckUpdates", "", AUTH_NONE, _check_updates,
           "Read-only pending-update check (APT simulation)."),
    Method("ApplySecurityUpdates",
           "org.allforone.daemon.apply-security-updates", AUTH_ADMIN,
           _apply_security_updates,
           "Apply Debian security updates via afo-update policy."),
    Method("ApplyBrandingUpdate",
           "org.allforone.daemon.apply-branding-update", AUTH_ADMIN,
           _apply_branding_update,
           "Apply AFO branding/assets update via afo-branding-update."),
    Method("RestartUnit", "org.allforone.daemon.restart-unit", AUTH_ADMIN,
           _restart_unit,
           "Restart one allowlisted AFO/security unit."),
    Method("CreateSnapshot", "org.allforone.daemon.create-snapshot",
           AUTH_ADMIN, _create_snapshot,
           "Create a pre-upgrade snapshot + backup marker."),
)


def main():
    """Prototype entry point: prints the API table. It does not serve
    D-Bus; see docs/development/AFO_DAEMON.md for what a binding needs."""
    import json
    print(json.dumps({"bus_name": BUS_NAME, "object_path": OBJECT_PATH,
                      "interface": INTERFACE,
                      "methods": AfoDaemon().introspect(),
                      "serving": False,
                      "note": "prototype core only; no D-Bus connection"},
                     indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
