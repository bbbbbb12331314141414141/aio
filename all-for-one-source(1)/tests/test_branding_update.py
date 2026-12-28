"""Tests for system/afo-update/afo-branding-update.

Fixture trees mimic the repo layout: source root containing
build/common/includes.chroot/. No network, no APT state touched.
"""
import importlib.machinery
import importlib.util
import json
import os
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "system/afo-update/afo-branding-update"


def load():
    loader = importlib.machinery.SourceFileLoader("afo_branding_update",
                                                  str(SCRIPT))
    spec = importlib.util.spec_from_loader("afo_branding_update", loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


M = load()


def make_tree(base, files):
    for rel, content in files.items():
        p = Path(base) / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        if isinstance(content, bytes):
            p.write_bytes(content)
        else:
            p.write_text(content)
    return Path(base)


class BrandingUpdateTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        base = Path(self.tmp.name)
        self.source = make_tree(base / "all-for-one-source(1)", {
            "build/common/includes.chroot/usr/share/afo/afo-brand/tokens.json": "{}",
            "build/common/includes.chroot/usr/share/wallpapers/AFOHeroDark/metadata.json": "{}",
            "build/common/includes.chroot/etc/apt/sources.list.d/evil.sources": "Types: deb",
            "build/common/includes.chroot/etc/passwd": "root::0:0:",
            "build/common/includes.chroot/usr/local/bin/afo-branding-update": "evil",
            "build/common/includes.chroot/usr/lib/afo/afo-welcome": b"\x7fELFbinary",
        })
        self.payload = self.source / "build/common/includes.chroot"
        self.dest = make_tree(base / "root", {
            "usr/share/afo/afo-brand/tokens.json": "old",
            "etc/apt/sources.list.d/debian.sources": "debian",
        })

    def test_config_defaults_and_parse(self):
        cfg = M.parse_config(
            "repo_url=https://github.com/bbbbbb12331314141414141/aio\n"
            "branch=main\nsource_subdir=all-for-one-source(1)\n")
        self.assertEqual(cfg["source_subdir"], "all-for-one-source(1)")
        M.validate_config(cfg)
        with self.assertRaises(ValueError):
            M.validate_config(dict(cfg, repo_url="http://example.com/x"))
        with self.assertRaises(ValueError):
            M.validate_config(dict(cfg, source_subdir="../escape"))

    def test_allowlist_rejects_apt_and_debian_paths(self):
        self.assertTrue(M.is_allowlisted("usr/share/afo/x"))
        self.assertFalse(M.is_allowlisted("etc/apt/sources.list.d/evil.sources"))
        self.assertFalse(M.is_allowlisted("etc/passwd"))
        self.assertFalse(M.is_allowlisted("usr/local/bin/afo-branding-update"))
        plan = M.plan(self.payload, self.dest)
        rejected = dict(plan["rejected"])
        self.assertIn("etc/apt/sources.list.d/evil.sources", rejected)
        self.assertIn("etc/passwd", rejected)

    def test_dry_run_plan_and_no_writes(self):
        plan = M.plan(self.payload, self.dest)
        self.assertIn("usr/share/afo/afo-brand/tokens.json", plan["changed"])
        self.assertIn("usr/share/wallpapers/AFOHeroDark/metadata.json",
                      plan["new"])
        # plan() is inspection only
        self.assertEqual(
            (self.dest / "usr/share/afo/afo-brand/tokens.json").read_text(),
            "old")

    def test_symlink_escape_rejected(self):
        link = self.payload / "usr/share/afo/evil-link"
        os.symlink("/etc/passwd", link)
        plan = M.plan(self.payload, self.dest)
        self.assertIn("usr/share/afo/evil-link", dict(plan["rejected"]))

    def test_arch_guard_skips_amd64_binary(self):
        plan = M.plan(self.payload, self.dest, machine="aarch64")
        self.assertIn("usr/lib/afo/afo-welcome", dict(plan["skipped"]))
        plan = M.plan(self.payload, self.dest, machine="x86_64")
        self.assertIn("usr/lib/afo/afo-welcome", plan["new"])

    def test_apply_backup_state_and_apt_untouched(self):
        cfg = M.validate_config(M.parse_config(""))
        plan = M.plan(self.payload, self.dest)
        state = M.apply_plan(self.payload, self.dest, plan, "abc123", cfg)
        self.assertEqual(
            (self.dest / "usr/share/afo/afo-brand/tokens.json").read_text(),
            "{}")
        backup = Path(state["backup"]) / "usr/share/afo/afo-brand/tokens.json"
        self.assertEqual(backup.read_text(), "old")
        saved = json.loads((self.dest /
                            "var/lib/afo/branding-update/state.json").read_text())
        self.assertEqual(saved["commit"], "abc123")
        self.assertEqual(saved["source_subdir"], "all-for-one-source(1)")
        # APT sources untouched, evil files never landed
        self.assertEqual(
            (self.dest / "etc/apt/sources.list.d/debian.sources").read_text(),
            "debian")
        self.assertFalse(
            (self.dest / "etc/apt/sources.list.d/evil.sources").exists())
        self.assertFalse((self.dest / "etc/passwd").exists())

    def test_rollback_on_failure(self):
        cfg = M.validate_config(M.parse_config(""))
        plan = M.plan(self.payload, self.dest)
        # Force failure: make a destination parent a regular file.
        blocker = self.dest / "usr/share/wallpapers"
        blocker.parent.mkdir(parents=True, exist_ok=True)
        blocker.write_text("block")
        with self.assertRaises(OSError):
            M.apply_plan(self.payload, self.dest, plan, "abc123", cfg)
        self.assertEqual(
            (self.dest / "usr/share/afo/afo-brand/tokens.json").read_text(),
            "old")

    # --- Auto-check (2026-12-25) + auto-apply (2026-12-26) ---

    def _fake_notify(self, action):
        script = Path(self.tmp.name) / "fake-notify.sh"
        script.write_text("#!/bin/sh\necho %s\n" % action)
        script.chmod(0o755)
        return str(script)

    def _cfg(self, **kw):
        cfg = M.validate_config(M.parse_config(""))
        cfg.update(kw)
        return cfg

    def test_check_notify_no_change_is_silent(self):
        # Make dest identical to payload allowlisted files.
        M.apply_plan(self.payload, self.dest,
                     M.plan(self.payload, self.dest), "c1", self._cfg())
        state = Path(self.tmp.name) / "state.json"
        rc = M.check_notify(self._cfg(), self.dest,
                            source_dir=str(self.source),
                            state_file=str(state),
                            notify_cmd=self._fake_notify("apply"))
        self.assertEqual(rc, 0)
        self.assertEqual(json.loads(state.read_text())["available"], 0)

    def test_check_notify_changed_dismiss_then_no_renag(self):
        # Prompt path remains when auto_apply is opted out.
        state = Path(self.tmp.name) / "state.json"
        rc = M.check_notify(self._cfg(auto_apply="no"), self.dest,
                            source_dir=str(self.source),
                            state_file=str(state),
                            notify_cmd=self._fake_notify("dismiss"))
        self.assertEqual(rc, 0)
        saved = json.loads(state.read_text())
        self.assertGreater(saved["available"], 0)
        self.assertIn("dismissed", saved)
        # Second check with an apply-returning notifier must not apply
        # (same update already dismissed): dest file stays old.
        M.check_notify(self._cfg(auto_apply="no"), self.dest,
                       source_dir=str(self.source),
                       state_file=str(state),
                       notify_cmd=self._fake_notify("apply"),
                       apply_cmd=["/bin/true"])
        self.assertEqual(
            (self.dest / "usr/share/afo/afo-brand/tokens.json").read_text(),
            "old")

    def test_check_notify_disabled_never_notifies(self):
        # auto_check=no disables everything; notify=no only silences
        # notifications in prompt mode (auto_apply=no). With the
        # default auto_apply=yes, notify=no still auto-applies
        # silently -- covered by test_auto_apply_notify_off_is_silent.
        state = Path(self.tmp.name) / "state.json"
        for cfg in (self._cfg(auto_check="no"),
                    self._cfg(notify="no", auto_apply="no")):
            rc = M.check_notify(cfg, self.dest,
                                source_dir=str(self.source),
                                state_file=str(state),
                                notify_cmd=self._fake_notify("apply"),
                                apply_cmd=["/bin/false"])
            self.assertEqual(rc, 0)
        self.assertEqual(
            (self.dest / "usr/share/afo/afo-brand/tokens.json").read_text(),
            "old")

    def test_check_notify_apply_uses_apply_cmd_only_on_consent(self):
        state = Path(self.tmp.name) / "state.json"
        marker = Path(self.tmp.name) / "applied"
        apply_script = Path(self.tmp.name) / "fake-apply.sh"
        apply_script.write_text("#!/bin/sh\ntouch %s\n" % marker)
        apply_script.chmod(0o755)
        rc = M.check_notify(self._cfg(auto_apply="no"), self.dest,
                            source_dir=str(self.source),
                            state_file=str(state),
                            notify_cmd=self._fake_notify("apply"),
                            apply_cmd=[str(apply_script)])
        self.assertEqual(rc, 0)
        self.assertTrue(marker.exists())

    def test_user_prefs_override_and_set_pref(self):
        user_conf = Path(self.tmp.name) / "user.conf"
        M.set_pref(str(user_conf), "notify", "no")
        M.set_pref(str(user_conf), "auto_check", "no")
        M.set_pref(str(user_conf), "auto_apply", "no")
        cfg = M.load_merged_config("/nonexistent/system.conf",
                                   str(user_conf))
        self.assertEqual(cfg["notify"], "no")
        self.assertEqual(cfg["auto_check"], "no")
        self.assertEqual(cfg["auto_apply"], "no")
        # Repo source cannot be redirected from the user file.
        user_conf.write_text("repo_url=https://github.com/evil/x\n"
                             "notify=no\n")
        cfg = M.load_merged_config("/nonexistent/system.conf",
                                   str(user_conf))
        self.assertEqual(cfg["repo_url"],
                         "https://github.com/bbbbbb12331314141414141/aio")
        with self.assertRaises(ValueError):
            M.set_pref(str(user_conf), "repo_url", "yes")
        with self.assertRaises(ValueError):
            M.validate_config(self._cfg(auto_check="maybe"))

    # --- Startup check, offline skip (Adrian, 2026-12-26) ---

    def test_wait_for_network_bounded(self):
        sleeps = []
        self.assertTrue(M.wait_for_network(
            120, probe=lambda: True, sleep=sleeps.append))
        self.assertEqual(sleeps, [])
        # Comes online after two polls.
        readings = iter([False, False, True])
        self.assertTrue(M.wait_for_network(
            120, interval_sec=5, probe=lambda: next(readings),
            sleep=sleeps.append))
        self.assertEqual(sleeps, [5, 5])
        # Never online: bounded by the timeout, then gives up.
        sleeps.clear()
        self.assertFalse(M.wait_for_network(
            12, interval_sec=5, probe=lambda: False,
            sleep=sleeps.append))
        self.assertEqual(sum(sleeps), 12)

    def test_startup_offline_skips_silently(self):
        state = Path(self.tmp.name) / "state.json"
        fetched = []
        orig_fetch = M.fetch
        M.fetch = lambda cfg, wd: fetched.append(wd)
        try:
            rc = M.check_notify(
                self._cfg(), self.dest, state_file=str(state),
                notify_cmd=self._fake_notify("apply"),
                apply_cmd=["/bin/false"], startup=True,
                network_wait=10, probe=lambda: False,
                sleep=lambda s: None)
        finally:
            M.fetch = orig_fetch
        self.assertEqual(rc, 0)
        self.assertEqual(fetched, [])  # skipped before any fetch
        saved = json.loads(state.read_text())
        self.assertEqual(saved["last_skip"], "offline at startup")
        self.assertEqual(
            (self.dest / "usr/share/afo/afo-brand/tokens.json").read_text(),
            "old")

    def test_startup_waits_then_notifies_on_change(self):
        state = Path(self.tmp.name) / "state.json"
        readings = iter([False, True])  # Wi-Fi associates after login
        orig_fetch = M.fetch
        M.fetch = lambda cfg, wd: (self.source, "startupcommit")
        try:
            rc = M.check_notify(
                self._cfg(auto_apply="no"), self.dest,
                state_file=str(state),
                notify_cmd=self._fake_notify("dismiss"),
                startup=True, network_wait=120,
                probe=lambda: next(readings), sleep=lambda s: None)
        finally:
            M.fetch = orig_fetch
        self.assertEqual(rc, 0)
        saved = json.loads(state.read_text())
        self.assertGreater(saved["available"], 0)
        self.assertIn("dismissed", saved)  # prompted, not auto-applied
        self.assertEqual(
            (self.dest / "usr/share/afo/afo-brand/tokens.json").read_text(),
            "old")

    def test_startup_disabled_never_waits_or_checks(self):
        state = Path(self.tmp.name) / "state.json"
        probes = []
        rc = M.check_notify(
            self._cfg(auto_check="no"), self.dest,
            state_file=str(state),
            notify_cmd=self._fake_notify("apply"),
            apply_cmd=["/bin/false"], startup=True,
            probe=lambda: probes.append(1) or True,
            sleep=lambda s: None)
        self.assertEqual(rc, 0)
        self.assertEqual(probes, [])

    def _fake_apply(self, rc=0):
        marker = Path(self.tmp.name) / "auto-applied"
        script = Path(self.tmp.name) / "fake-autoapply.sh"
        script.write_text("#!/bin/sh\ntouch %s\nexit %d\n"
                          % (marker, rc))
        script.chmod(0o755)
        return str(script), marker

    def test_auto_apply_on_startup_without_prompt(self):
        # Default policy: changed update applies with no Apply/
        # Dismiss prompt; only a completion notification is sent.
        state = Path(self.tmp.name) / "state.json"
        apply_script, marker = self._fake_apply(0)
        notes = Path(self.tmp.name) / "notes.log"
        notify = Path(self.tmp.name) / "fake-done-notify.sh"
        notify.write_text("#!/bin/sh\necho \"$@\" >> %s\n" % notes)
        notify.chmod(0o755)
        readings = iter([False, True])  # network comes up after login
        orig_fetch = M.fetch
        M.fetch = lambda cfg, wd: (self.source, "autocommit")
        try:
            rc = M.check_notify(
                self._cfg(), self.dest, state_file=str(state),
                notify_cmd=str(notify), apply_cmd=[apply_script],
                startup=True, network_wait=120,
                probe=lambda: next(readings), sleep=lambda s: None)
        finally:
            M.fetch = orig_fetch
        self.assertEqual(rc, 0)
        self.assertTrue(marker.exists())
        saved = json.loads(state.read_text())
        self.assertEqual(saved["available"], 0)
        self.assertIn("last_auto_apply", saved)
        self.assertEqual(saved["last_applied_commit"], "autocommit")
        self.assertNotIn("dismissed", saved)
        text = notes.read_text()
        self.assertIn("All For One updated", text)
        self.assertNotIn("--action", text)  # no prompt actions

    def test_auto_apply_notify_off_is_silent(self):
        state = Path(self.tmp.name) / "state.json"
        apply_script, marker = self._fake_apply(0)
        notes = Path(self.tmp.name) / "notes.log"
        notify = Path(self.tmp.name) / "fake-done-notify.sh"
        notify.write_text("#!/bin/sh\necho x >> %s\n" % notes)
        notify.chmod(0o755)
        rc = M.check_notify(self._cfg(notify="no"), self.dest,
                            source_dir=str(self.source),
                            state_file=str(state),
                            notify_cmd=str(notify),
                            apply_cmd=[apply_script])
        self.assertEqual(rc, 0)
        self.assertTrue(marker.exists())
        self.assertFalse(notes.exists())

    def test_auto_apply_failure_logs_and_keeps_available(self):
        state = Path(self.tmp.name) / "state.json"
        apply_script, marker = self._fake_apply(3)
        rc = M.check_notify(self._cfg(), self.dest,
                            source_dir=str(self.source),
                            state_file=str(state),
                            notify_cmd=self._fake_notify("apply"),
                            apply_cmd=[apply_script])
        self.assertEqual(rc, 3)
        saved = json.loads(state.read_text())
        self.assertGreater(saved["available"], 0)
        self.assertIn("last_error", saved)
        self.assertIn("last_auto_apply_failed", saved)

    def test_auto_apply_rollback_restores_on_failure(self):
        # Real apply path: failure mid-apply rolls back (existing
        # apply_plan guarantee the auto-apply helper relies on).
        cfg = self._cfg()
        plan = M.plan(self.payload, self.dest)
        blocker = self.dest / "usr/share/wallpapers"
        blocker.parent.mkdir(parents=True, exist_ok=True)
        blocker.write_text("block")
        with self.assertRaises(OSError):
            M.apply_plan(self.payload, self.dest, plan, "c9", cfg)
        self.assertEqual(
            (self.dest / "usr/share/afo/afo-brand/tokens.json").read_text(),
            "old")

    def test_auto_apply_trust_root_excluded_from_channel(self):
        for rel in ("usr/libexec/afo-branding-autoapply",
                    "usr/local/bin/afo-branding-update",
                    "etc/afo/branding-update.conf",
                    "etc/systemd/user/afo-branding-startup.service",
                    "etc/systemd/user/afo-branding-check.service",
                    "etc/systemd/user/afo-branding-check.timer",
                    "etc/systemd/system/afo-daemon.service",
                    "usr/share/polkit-1/actions/org.allforone.policy",
                    "usr/lib/afo/afo-daemon/afo_daemon.py",
                    "etc/apt/sources.list.d/evil.sources"):
            self.assertFalse(M.is_allowlisted(rel), rel)
        helper = (ROOT / "build/common/includes.chroot/usr/libexec/"
                  "afo-branding-autoapply")
        text = helper.read_text()
        self.assertIn("no arguments accepted", text)
        self.assertIn("exec /usr/local/bin/afo-branding-update "
                      "apply --yes", text)
        self.assertTrue(os.access(helper, os.X_OK))
        policy = (ROOT / "build/common/includes.chroot/usr/share/"
                  "polkit-1/actions/org.allforone.policy").read_text()
        self.assertIn("org.allforone.branding-update.autoapply", policy)
        self.assertIn("<allow_active>yes</allow_active>", policy)
        self.assertIn("/usr/libexec/afo-branding-autoapply", policy)
        # Manual apply action still requires admin auth.
        self.assertIn("org.allforone.branding-update.apply", policy)
        self.assertIn("<allow_active>auth_admin_keep</allow_active>",
                      policy)

    def test_user_timer_units_and_hook_wiring(self):
        base = ROOT / "build/common/includes.chroot/etc/systemd/user"
        timer = (base / "afo-branding-check.timer").read_text()
        service = (base / "afo-branding-check.service").read_text()
        startup = (base / "afo-branding-startup.service").read_text()
        self.assertIn("OnUnitActiveSec=6h", timer)
        self.assertIn("WantedBy=timers.target", timer)
        # Startup check replaces the old 10-min-after-boot first run.
        self.assertNotIn("OnBootSec=10min", timer)
        self.assertIn("afo-branding-update check-notify", service)
        self.assertIn("check-notify --startup", startup)
        self.assertIn("WantedBy=graphical-session.target", startup)
        hook = (ROOT / "build/common/hooks/live/"
                "0220-afo-maintenance.hook.chroot").read_text()
        self.assertIn("afo-branding-check.timer", hook)
        self.assertIn("afo-branding-startup.service", hook)
        self.assertIn("graphical-session.target.wants/"
                      "afo-branding-startup.service", hook)
        # Trigger units are trust root: excluded from the channel.
        self.assertFalse(M.is_allowlisted(
            "etc/systemd/user/afo-branding-startup.service"))
        conf = (ROOT / "build/common/includes.chroot/etc/afo/"
                "branding-update.conf").read_text()
        self.assertIn("auto_check=yes", conf)
        self.assertIn("auto_apply=yes", conf)
        self.assertIn("notify=yes", conf)
        pkgs = (ROOT / "build/common/packages/"
                "afo-maintenance.list.chroot").read_text()
        self.assertIn("libnotify-bin", pkgs)
        self.assertFalse(M.is_allowlisted(
            "etc/systemd/user/afo-branding-check.timer"))

    def test_settings_toggles_wired_to_real_backend(self):
        cpp = (ROOT / "desktop/afo-settings/AfoBackend.cpp").read_text()
        for token in ("branding-autocheck-", "branding-autoapply-",
                      "branding-notify-",
                      "branding-check-now", "branding-apply",
                      "set-pref", "check-notify", "auto_apply"):
            self.assertIn(token, cpp)

    def test_image_config_records_source(self):
        conf = (ROOT / "build/common/includes.chroot/etc/afo/"
                "branding-update.conf").read_text()
        cfg = M.validate_config(M.parse_config(conf))
        self.assertEqual(cfg["repo_url"],
                         "https://github.com/bbbbbb12331314141414141/aio")
        self.assertEqual(cfg["branch"], "main")
        self.assertEqual(cfg["source_subdir"], "all-for-one-source(1)")
        tool = (ROOT / "build/common/includes.chroot/usr/local/bin/"
                "afo-branding-update")
        self.assertEqual(tool.read_bytes(), SCRIPT.read_bytes())


if __name__ == "__main__":
    unittest.main()

class NetworkStateTest(unittest.TestCase):
    def test_local_only_is_offline(self):
        import unittest.mock as mock
        for state, expected in (("connected", True),
                                ("connected (local only)", False),
                                ("connected (site only)", False),
                                ("disconnected", False)):
            with mock.patch.object(M.subprocess, "run") as run:
                run.return_value.stdout = state + "\n"
                self.assertEqual(M.network_online(), expected, state)
