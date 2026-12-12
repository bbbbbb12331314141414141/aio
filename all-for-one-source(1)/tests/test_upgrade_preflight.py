"""Tests for system/afo-update/afo-upgrade-preflight.

The preflight script is stdlib-only and every check takes an injectable
environment, so these tests fake dpkg/apt output, disk usage, network and
power state with temporary directories. They never run a live release
upgrade and never touch the host's APT state.
"""

import importlib.machinery
import importlib.util
import io
import json
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "system/afo-update/afo-upgrade-preflight"


def load_preflight():
    # No .py extension, so an explicit loader is required.
    loader = importlib.machinery.SourceFileLoader(
        "afo_upgrade_preflight", str(SCRIPT))
    spec = importlib.util.spec_from_loader("afo_upgrade_preflight", loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


pf = load_preflight()

GIB = 1024 ** 3


class FakeEnvBuilder:
    """Build a preflight Env whose system is fully faked."""

    def __init__(self, tmp):
        self.tmp = Path(tmp)
        self.sources_list = self.tmp / "sources.list"
        self.sources_dir = self.tmp / "sources.list.d"
        self.sources_dir.mkdir()
        self.snapshot_dir = self.tmp / "snapshot"
        self.backup_marker = self.tmp / "backup-point.txt"
        self.inventory_file = self.tmp / "owned-files.txt"
        self.afo_release = self.tmp / "afo-release"
        self.power_dir = self.tmp / "power_supply"
        self.power_dir.mkdir()
        # Command outputs, keyed by argv tuple.
        self.cmds = {
            ("dpkg", "--get-selections"): (0, "", ""),
            ("dpkg", "--audit"): (0, "", ""),
            ("dpkg", "-l"): (0, "", ""),
        }
        self.free_bytes = 20 * GIB
        self.boot_free_bytes = 500 * 1024 * 1024
        self.boot_separate = False
        self.http_ok = True
        self.virt = "kvm"

    # -- fake system primitives -------------------------------------------
    def run_cmd(self, argv):
        return self.cmds.get(tuple(argv), (127, "", "command not faked"))

    def disk_usage(self, path):
        if str(path) == "/boot":
            return (1 * GIB, 0, self.boot_free_bytes)
        return (100 * GIB, 100 * GIB - self.free_bytes, self.free_bytes)

    def http_head(self, url):
        return self.http_ok

    def detect_virt(self):
        return self.virt

    # -- fixture setup -----------------------------------------------------
    def write_codename_sources(self):
        self.sources_list.write_text(
            "deb http://deb.debian.org/debian trixie main contrib "
            "non-free-firmware\n"
            "deb http://deb.debian.org/debian trixie-updates main contrib "
            "non-free-firmware\n"
            "deb http://security.debian.org/debian-security trixie-security "
            "main contrib non-free-firmware\n",
            encoding="utf-8")

    def write_afo_identity(self):
        self.afo_release.write_text(
            'NAME="All For One"\nID=afo\nID_LIKE=debian\n',
            encoding="utf-8")

    def write_inventory(self, *paths):
        owned = self.tmp / "owned-file.txt"
        owned.write_text("afo owned file\n", encoding="utf-8")
        lines = [str(p) if p else str(owned) for p in paths] or [str(owned)]
        self.inventory_file.write_text("\n".join(lines) + "\n",
                                       encoding="utf-8")

    def write_snapshot(self):
        self.snapshot_dir.mkdir(exist_ok=True)
        (self.snapshot_dir / "dpkg-selections.txt").write_text(
            "bash\t\t\t\t\t\tinstall\n", encoding="utf-8")
        (self.snapshot_dir / "apt-sources").mkdir(exist_ok=True)
        (self.snapshot_dir / "afo-owned-files.txt").write_text(
            "owned\n", encoding="utf-8")
        self.backup_marker.write_text(
            "2026-12-11 full disk image on external media\n",
            encoding="utf-8")

    def env(self):
        return pf.Env(
            release="trixie",
            target="forky",
            sources_list=self.sources_list,
            sources_dir=self.sources_dir,
            snapshot_dir=self.snapshot_dir,
            backup_marker=self.backup_marker,
            inventory_file=self.inventory_file,
            afo_release_file=self.afo_release,
            power_supply_dir=self.power_dir,
            run_cmd=self.run_cmd,
            disk_usage=self.disk_usage,
            http_head=self.http_head,
            detect_virt=self.detect_virt,
        )

    def good_env(self):
        """An environment where every check should pass."""
        self.write_codename_sources()
        self.write_afo_identity()
        self.write_inventory()
        self.write_snapshot()
        return self.env()


class PreflightTests(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.fx = FakeEnvBuilder(self._tmp.name)

    def run_checks(self, env):
        return {r.check_id: r for r in pf.run_all(env)}

    # -- all-pass ----------------------------------------------------------
    def test_all_pass(self):
        env = self.fx.good_env()
        results = self.run_checks(env)
        self.assertEqual(len(results), 8)
        for check_id, result in results.items():
            self.assertEqual(result.status, "pass", f"{check_id}: {result.detail}")
        failed, warned = pf.summarize(list(results.values()))
        self.assertEqual((failed, warned), (0, 0))

    # -- disk --------------------------------------------------------------
    def test_insufficient_disk(self):
        env = self.fx.good_env()
        self.fx.free_bytes = 2 * GIB  # below the 10 GiB default
        result = pf.check_disk_space(env)
        self.assertEqual(result.status, "fail")
        self.assertIn("2.0 GiB", result.detail)
        self.assertIn("10 GiB", result.detail)

    def test_disk_threshold_is_configurable(self):
        env = self.fx.good_env()
        self.fx.free_bytes = 2 * GIB
        env.min_free_gb = 1.0
        self.assertEqual(pf.check_disk_space(env).status, "pass")

    # -- APT sources ---------------------------------------------------------
    def test_non_codename_sources_flagged(self):
        env = self.fx.good_env()
        self.fx.sources_list.write_text(
            "deb http://deb.debian.org/debian stable main\n"
            "deb http://deb.debian.org/debian trixie-updates main\n",
            encoding="utf-8")
        result = pf.check_apt_sources(env)
        self.assertEqual(result.status, "fail")
        self.assertIn("stable", result.detail)

    def test_testing_suite_flagged(self):
        env = self.fx.good_env()
        self.fx.sources_list.write_text(
            "deb http://deb.debian.org/debian testing main\n",
            encoding="utf-8")
        result = pf.check_apt_sources(env)
        self.assertEqual(result.status, "fail")
        self.assertIn("testing", result.detail)

    def test_mixed_codenames_flagged(self):
        env = self.fx.good_env()
        self.fx.sources_list.write_text(
            "deb http://deb.debian.org/debian trixie main\n"
            "deb http://deb.debian.org/debian forky main\n",
            encoding="utf-8")
        result = pf.check_apt_sources(env)
        self.assertEqual(result.status, "fail")

    def test_deb822_sources_parsed(self):
        env = self.fx.good_env()
        self.fx.sources_list.unlink()
        (self.fx.sources_dir / "debian.sources").write_text(
            "Types: deb\n"
            "URIs: http://deb.debian.org/debian\n"
            "Suites: trixie trixie-updates\n"
            "Components: main contrib non-free-firmware\n",
            encoding="utf-8")
        result = pf.check_apt_sources(env)
        self.assertEqual(result.status, "pass", result.detail)

    def test_deb822_suite_pinned_flagged(self):
        env = self.fx.good_env()
        self.fx.sources_list.unlink()
        (self.fx.sources_dir / "debian.sources").write_text(
            "Types: deb\nURIs: http://deb.debian.org/debian\n"
            "Suites: stable\nComponents: main\n",
            encoding="utf-8")
        result = pf.check_apt_sources(env)
        self.assertEqual(result.status, "fail")
        self.assertIn("stable", result.detail)

    def test_no_sources_flagged(self):
        env = self.fx.good_env()
        self.fx.sources_list.unlink()
        result = pf.check_apt_sources(env)
        self.assertEqual(result.status, "fail")
        self.assertIn("no APT source entries", result.detail)

    def test_third_party_repo_warns_but_does_not_fail(self):
        env = self.fx.good_env()
        self.fx.sources_list.write_text(
            "deb http://deb.debian.org/debian trixie main\n"
            "deb http://example.com/apt trixie main\n",
            encoding="utf-8")
        result = pf.check_apt_sources(env)
        self.assertEqual(result.status, "warn")
        self.assertIn("third-party", result.detail)

    # -- held / broken packages ----------------------------------------------
    def test_held_packages(self):
        env = self.fx.good_env()
        self.fx.cmds[("dpkg", "--get-selections")] = (
            0, "bash\t\t\t\t\t\tinstall\n"
               "linux-image-amd64\t\t\t\thold\n", "")
        result = pf.check_packages_held(env)
        self.assertEqual(result.status, "fail")
        self.assertIn("linux-image-amd64", result.detail)

    def test_broken_package_detection(self):
        env = self.fx.good_env()
        # dpkg -l: "iF" = half-configured, "iU" = unpacked.
        self.fx.cmds[("dpkg", "-l")] = (
            0,
            "Desired=Unknown/Install/Remove/Purge/Hold\n"
            "| Status=Not/Inst/Conf-files/Unpacked/halF-conf/Half-inst/"
            "trig-aWait/Trig-pend\n"
            "||/ Name           Version      Architecture Description\n"
            "ii  bash           5.2.15-2     amd64        GNU Bourne Again SHell\n"
            "iF  broken-pkg     1.0-1        amd64        half-configured\n"
            "iU  unpacked-pkg   2.0-1        amd64        unpacked only\n",
            "")
        result = pf.check_packages_broken(env)
        self.assertEqual(result.status, "fail")
        self.assertIn("broken-pkg", result.detail)
        self.assertIn("unpacked-pkg", result.detail)

    def test_dpkg_audit_output_flagged(self):
        env = self.fx.good_env()
        self.fx.cmds[("dpkg", "--audit")] = (
            0, "The following packages are in a mess due to serious "
               "problems during installation:\n broken-pkg\n", "")
        result = pf.check_packages_broken(env)
        self.assertEqual(result.status, "fail")
        self.assertIn("broken-pkg", result.detail)

    def test_pending_dpkg_configure_is_not_a_clean_pass(self):
        # Triggers pending (iT) is unfinished work: warn, not fail.
        env = self.fx.good_env()
        self.fx.cmds[("dpkg", "-l")] = (
            0,
            "ii  bash           5.2.15-2     amd64        GNU Bourne Again SHell\n"
            "iT  trigger-pkg    1.0-1        amd64        triggers pending\n",
            "")
        result = pf.check_packages_broken(env)
        self.assertEqual(result.status, "warn")
        self.assertIn("trigger-pkg", result.detail)

    # -- network -------------------------------------------------------------
    def test_network_unreachable(self):
        env = self.fx.good_env()
        self.fx.http_ok = False
        result = pf.check_network(env)
        self.assertEqual(result.status, "fail")
        self.assertIn("deb.debian.org", result.detail)

    # -- AFO inventory -------------------------------------------------------
    def test_missing_afo_inventory_flagged(self):
        env = self.fx.good_env()
        self.fx.inventory_file.unlink()
        result = pf.check_afo_inventory(env)
        self.assertEqual(result.status, "fail")
        self.assertIn("inventory", result.detail)

    def test_missing_afo_release_flagged(self):
        env = self.fx.good_env()
        self.fx.afo_release.unlink()
        result = pf.check_afo_inventory(env)
        self.assertEqual(result.status, "fail")
        self.assertIn("afo-release", result.detail)

    # -- power ---------------------------------------------------------------
    def test_on_battery_fails(self):
        env = self.fx.good_env()
        self.fx.virt = "none"
        bat = self.fx.power_dir / "BAT0"
        bat.mkdir()
        (bat / "type").write_text("Battery\n", encoding="utf-8")
        ac = self.fx.power_dir / "AC0"
        ac.mkdir()
        (ac / "type").write_text("Mains\n", encoding="utf-8")
        (ac / "online").write_text("0\n", encoding="utf-8")
        result = pf.check_power(env)
        self.assertEqual(result.status, "fail")
        self.assertIn("battery", result.detail)

    def test_on_ac_passes(self):
        env = self.fx.good_env()
        self.fx.virt = "none"
        bat = self.fx.power_dir / "BAT0"
        bat.mkdir()
        (bat / "type").write_text("Battery\n", encoding="utf-8")
        ac = self.fx.power_dir / "AC0"
        ac.mkdir()
        (ac / "type").write_text("Mains\n", encoding="utf-8")
        (ac / "online").write_text("1\n", encoding="utf-8")
        self.assertEqual(pf.check_power(env).status, "pass")

    def test_vm_passes_with_note(self):
        env = self.fx.good_env()
        self.fx.virt = "kvm"
        result = pf.check_power(env)
        self.assertEqual(result.status, "pass")
        self.assertIn("kvm", result.detail)

    # -- snapshot ------------------------------------------------------------
    def test_missing_snapshot_flagged(self):
        env = self.fx.good_env()
        # Snapshot dir exists but the backup marker is gone.
        self.fx.backup_marker.unlink()
        result = pf.check_snapshot(env)
        self.assertEqual(result.status, "fail")
        self.assertIn("backup", result.detail)

    def test_missing_snapshot_dir_flagged(self):
        env = self.fx.good_env()
        import shutil
        shutil.rmtree(self.fx.snapshot_dir)
        result = pf.check_snapshot(env)
        self.assertEqual(result.status, "fail")
        self.assertIn("snapshot directory missing", result.detail)

    def test_partial_snapshot_flagged(self):
        env = self.fx.good_env()
        (self.fx.snapshot_dir / "dpkg-selections.txt").unlink()
        result = pf.check_snapshot(env)
        self.assertEqual(result.status, "fail")
        self.assertIn("dpkg-selections.txt", result.detail)

    # -- CLI / reporting ------------------------------------------------------
    def test_main_exits_1_and_writes_report_on_failure(self):
        # Force a disk failure via an impossible threshold; use temp paths
        # for everything else so the host's APT state is untouched.
        report = Path(self._tmp.name) / "preflight.txt"
        argv = [
            "--sources-list", str(self.fx.sources_list),
            "--sources-dir", str(self.fx.sources_dir),
            "--snapshot-dir", str(self.fx.snapshot_dir),
            "--backup-marker", str(self.fx.backup_marker),
            "--inventory", str(self.fx.inventory_file),
            "--afo-release", str(self.fx.afo_release),
            "--min-free-gb", "1000000",
            "--report", str(report),
        ]
        buf = io.StringIO()
        with redirect_stdout(buf):
            rc = pf.main(argv)
        self.assertEqual(rc, 1)
        self.assertIn("FAIL", buf.getvalue())
        self.assertTrue(report.is_file())
        self.assertIn("disk-space", report.read_text(encoding="utf-8"))

    def test_json_output_shape(self):
        env = self.fx.good_env()
        results = pf.run_all(env)
        data = json.loads(pf.render_json(results, env))
        self.assertEqual(data["overall"], "pass")
        self.assertEqual(data["release"], "trixie")
        self.assertEqual(data["target"], "forky")
        self.assertEqual(len(data["checks"]), 8)
        self.assertTrue(all(c["status"] == "pass" for c in data["checks"]))

    def test_script_is_read_only_about_upgrades(self):
        # The script must contain no upgrade-performing command.
        text = SCRIPT.read_text(encoding="utf-8")
        for forbidden in ("full-upgrade", "apt-get install", "apt install",
                          "dist-upgrade"):
            self.assertNotIn(forbidden, text)


if __name__ == "__main__":
    unittest.main()
