"""Tests for system/afo-daemon/afo_daemon.py prototype core.

No D-Bus, no polkit, no mutation: authorizer and probes are faked.
"""
import importlib.util
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def load():
    spec = importlib.util.spec_from_file_location(
        "afo_daemon", ROOT / "system/afo-daemon/afo_daemon.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


daemon_mod = load()
CALLER = daemon_mod.Caller(unique_name=":1.42", uid=1000, pid=4242)


class AfoDaemonTests(unittest.TestCase):
    def test_read_only_methods_need_no_authorizer(self):
        daemon = daemon_mod.AfoDaemon(probes={"status": lambda: "ok"})
        result = daemon.dispatch("GetStatus", CALLER)
        self.assertEqual(result["status"], "ok")
        # Absent probes are honest unknowns.
        self.assertEqual(result["failed_units"], "unknown")
        self.assertEqual(daemon.dispatch("CheckUpdates", CALLER)["updates"],
                         "unknown")

    def test_unknown_method_refused(self):
        daemon = daemon_mod.AfoDaemon(authorizer=lambda a, c: True)
        for name in ("RunCommand", "WriteFile", "InstallPackage", ""):
            with self.assertRaises(daemon_mod.DaemonError):
                daemon.dispatch(name, CALLER, {"cmd": "id"})

    def test_privileged_fails_closed_without_authorizer(self):
        daemon = daemon_mod.AfoDaemon()
        with self.assertRaises(daemon_mod.DaemonError) as ctx:
            daemon.dispatch("ApplySecurityUpdates", CALLER,
                            {"confirm": True})
        self.assertIn("AccessDenied", ctx.exception.name)
        self.assertFalse(daemon.audit_log[-1]["approved"])

    def test_privileged_fails_closed_on_authorizer_error_or_non_true(self):
        for authorizer in (lambda a, c: (_ for _ in ()).throw(RuntimeError()),
                           lambda a, c: "yes", lambda a, c: 1,
                           lambda a, c: False):
            daemon = daemon_mod.AfoDaemon(authorizer=authorizer)
            with self.assertRaises(daemon_mod.DaemonError):
                daemon.dispatch("CreateSnapshot", CALLER, {"label": "x"})

    def test_authorization_is_per_action(self):
        seen = []
        def authorizer(action, caller):
            seen.append(action)
            return action == "org.allforone.daemon.create-snapshot"
        daemon = daemon_mod.AfoDaemon(authorizer=authorizer)
        result = daemon.dispatch("CreateSnapshot", CALLER, {"label": "pre"})
        self.assertTrue(result["dry_run"])
        self.assertFalse(result["performed"])
        with self.assertRaises(daemon_mod.DaemonError):
            daemon.dispatch("ApplyBrandingUpdate", CALLER, {"confirm": True})
        self.assertEqual(seen, ["org.allforone.daemon.create-snapshot",
                                "org.allforone.daemon.apply-branding-update"])

    def test_confirm_required_for_apply_methods(self):
        daemon = daemon_mod.AfoDaemon(authorizer=lambda a, c: True)
        for method in ("ApplySecurityUpdates", "ApplyBrandingUpdate"):
            for args in ({}, {"confirm": False}, {"confirm": "true"},
                         {"confirm": True, "packages": ["curl"]}):
                with self.assertRaises(daemon_mod.DaemonError):
                    daemon.dispatch(method, CALLER, args)
            result = daemon.dispatch(method, CALLER, {"confirm": True})
            self.assertFalse(result["performed"])

    def test_restart_unit_allowlist(self):
        daemon = daemon_mod.AfoDaemon(authorizer=lambda a, c: True)
        result = daemon.dispatch("RestartUnit", CALLER,
                                 {"unit": "afo-shield-onaccess.service"})
        self.assertIn("afo-shield-onaccess.service", result["plan"])
        for unit in ("sshd.service", "afo-firewall.service; rm -rf /",
                     "../afo-firewall.service", "afo-firewall",
                     "multi-user.target", 42):
            with self.assertRaises(daemon_mod.DaemonError):
                daemon.dispatch("RestartUnit", CALLER, {"unit": unit})

    def test_snapshot_label_validation(self):
        daemon = daemon_mod.AfoDaemon(authorizer=lambda a, c: True)
        for label in ("../etc", "a b", "", "x" * 65, "a/b"):
            with self.assertRaises(daemon_mod.DaemonError):
                daemon.dispatch("CreateSnapshot", CALLER, {"label": label})

    def test_policy_file_matches_dispatch_table(self):
        policy = (ROOT / "system/afo-daemon/org.allforone.daemon.policy"
                  ).read_text(encoding="utf-8")
        for entry in daemon_mod.AfoDaemon().introspect():
            if entry["auth"] == "auth_admin":
                self.assertIn('id="%s"' % entry["action_id"], policy)
        # No implicit yes / auth_self anywhere in the policy.
        self.assertNotIn(">yes<", policy)
        self.assertNotIn(">auth_self<", policy)
        self.assertEqual(policy.count(">auth_admin<"), 12)  # 4 actions x 3

    def test_service_unit_is_sandboxed_and_not_root(self):
        unit = (ROOT / "system/afo-daemon/afo-daemon.service").read_text(
            encoding="utf-8")
        for needle in ("User=afo-daemon", "ProtectSystem=strict",
                       "NoNewPrivileges=yes", "CapabilityBoundingSet=\n",
                       "PrivateNetwork=yes", "BusName=org.allforone.Daemon"):
            self.assertIn(needle, unit)
        self.assertNotIn("User=root", unit)


if __name__ == "__main__":
    unittest.main()
