"""Tests for system/afo-info/afo-info.py diagnostics (Milestone 4).

Injected temp files / fake runner / fake environ; never depends on the
host's systemd, APT sources or desktop session.
"""
import importlib.util
import json
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "system/afo-info/afo-info.py"


def load():
    spec = importlib.util.spec_from_file_location("afo_info", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


info_mod = load()


def no_systemctl(argv):
    return None


def fake_systemctl(argv):
    if argv[1] == "is-active":
        states = {"firewalld.service": "active",
                  "afo-firewall.service": "active",
                  "clamav-daemon.service": "active",
                  "afo-shield-onaccess.service": "inactive"}
        return (0, states[argv[2]] + "\n", "")
    if argv[1] == "--failed":
        return (0, "● afo-example.service loaded failed failed Example\n"
                   "other.mount loaded failed failed Mount\n", "")
    return (1, "", "unexpected")


class AfoInfoTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def collect(self, **kw):
        defaults = dict(
            os_release_paths=(str(self.dir / "afo-release"),),
            branding_conf=str(self.dir / "branding-update.conf"),
            sources_list=str(self.dir / "sources.list"),
            sources_dir=str(self.dir / "sources.list.d"),
            meminfo_path=str(self.dir / "meminfo"),
            disk_paths=(str(self.dir),),
            environ={}, runner=no_systemctl)
        defaults.update(kw)
        return info_mod.collect(**defaults)

    def test_backward_compatible_fields(self):
        (self.dir / "afo-release").write_text(
            'NAME="All For One"\nVERSION="0.1"\nVERSION_ID="0.1"\n'
            'ID=afo\nID_LIKE=debian\n')
        info = self.collect()
        for key in ("name", "version", "version_id", "id", "id_like",
                    "architecture", "kernel", "package_maintenance",
                    "branding_source"):
            self.assertIn(key, info)
        self.assertEqual(info["name"], "All For One")
        self.assertEqual(info["id"], "afo")
        self.assertIn("Debian maintains", info["package_maintenance"])
        json.dumps(info)  # fully JSON-serializable

    def test_apt_lane_codename_suites_and_deb822(self):
        (self.dir / "sources.list").write_text(
            "deb http://deb.debian.org/debian trixie main contrib\n"
            "# deb http://deb.debian.org/debian stable main\n"
            "deb [arch=amd64] http://security.debian.org/debian-security "
            "trixie-security main\n")
        sources_d = self.dir / "sources.list.d"
        sources_d.mkdir()
        (sources_d / "debian.sources").write_text(
            "Types: deb\nURIs: http://deb.debian.org/debian\n"
            "Suites: trixie-updates\nComponents: main\n")
        lane = self.collect()["update_lanes"]["debian_apt"]
        self.assertEqual(lane["status"], "configured")
        self.assertEqual(lane["suites"],
                         ["trixie", "trixie-security", "trixie-updates"])
        self.assertEqual(lane["codenames"], ["trixie"])

    def test_apt_lane_unknown_when_no_sources(self):
        lane = self.collect()["update_lanes"]["debian_apt"]
        self.assertEqual(lane["status"], "unknown")
        self.assertEqual(lane["suites"], [])

    def test_branding_lane_configured_vs_defaults(self):
        lane = self.collect()["update_lanes"]["afo_branding"]
        self.assertFalse(lane["configured"])
        self.assertIn("all-for-one-source(1)", lane["summary"])
        (self.dir / "branding-update.conf").write_text(
            "repo_url=https://example.invalid/aio\nbranch=main\n"
            "source_subdir=all-for-one-source(1)\n")
        lane = self.collect()["update_lanes"]["afo_branding"]
        self.assertTrue(lane["configured"])
        self.assertEqual(lane["repo_url"], "https://example.invalid/aio")

    def test_posture_and_failed_units_unknown_without_systemctl(self):
        info = self.collect()
        self.assertEqual(info["security_posture"]["status"], "unknown")
        self.assertTrue(all(s == "unknown" for s in
                            info["security_posture"]["units"].values()))
        self.assertEqual(info["failed_units"]["status"], "unknown")
        self.assertIsNone(info["failed_units"]["units"])

    def test_posture_and_failed_units_reported(self):
        info = self.collect(runner=fake_systemctl)
        units = info["security_posture"]["units"]
        self.assertEqual(units["firewalld"], "active")
        self.assertEqual(units["afo_shield_onaccess"], "inactive")
        self.assertEqual(info["failed_units"]["units"],
                         ["afo-example.service", "other.mount"])

    def test_not_booted_with_systemd_is_unknown(self):
        def runner(argv):
            return (1, "", "System has not been booted with systemd as "
                           "init system (PID 1). Can't operate.")
        info = self.collect(runner=runner)
        self.assertEqual(info["failed_units"]["status"], "unknown")
        self.assertEqual(info["security_posture"]["status"], "unknown")

    def test_desktop_from_environ_and_unknown_outside_session(self):
        desktop = self.collect(environ={
            "XDG_CURRENT_DESKTOP": "KDE", "DESKTOP_SESSION": "plasma",
            "XDG_SESSION_TYPE": "wayland",
            "WAYLAND_DISPLAY": "wayland-0"})["desktop"]
        self.assertEqual(desktop["desktop"], "KDE")
        self.assertEqual(desktop["session_type"], "wayland")
        desktop = self.collect()["desktop"]
        self.assertEqual(desktop["desktop"], "unknown")
        self.assertEqual(desktop["session_type"], "unknown")

    def test_memory_and_disk(self):
        (self.dir / "meminfo").write_text(
            "MemTotal:       16384000 kB\nMemAvailable:    8192000 kB\n"
            "SwapTotal:       2097152 kB\nSwapFree:        2097152 kB\n")
        info = self.collect()
        self.assertEqual(info["memory"]["total_bytes"], 16384000 * 1024)
        self.assertEqual(info["memory"]["used_bytes"],
                         (16384000 - 8192000) * 1024)
        self.assertGreater(info["disk"][0]["total_bytes"], 0)
        # Missing meminfo -> unknown, never zero.
        info = self.collect(meminfo_path=str(self.dir / "absent"))
        self.assertEqual(info["memory"]["status"], "unknown")
        self.assertIsNone(info["memory"]["total_bytes"])

    def test_human_output_mentions_lanes_and_unknowns(self):
        text = info_mod._human(self.collect())
        self.assertIn("Debian APT lane: unknown", text)
        self.assertIn("Failed units: unknown", text)
        self.assertIn("Branding/assets:", text)


if __name__ == "__main__":
    unittest.main()
