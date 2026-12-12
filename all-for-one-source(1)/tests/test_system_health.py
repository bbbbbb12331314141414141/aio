"""Tests for system/afo-recovery/afo-health.

Standard library only. All date math uses fixed reference dates so the
tests do not rot as real time passes.
"""

import importlib.util
from importlib.machinery import SourceFileLoader
import json
import subprocess
import sys
import tempfile
import unittest
from datetime import date, datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
HEALTH_PATH = ROOT / "system" / "afo-recovery" / "afo-health"

# Fixed reference dates (not "today"): the tests must give the same
# answer whenever they run.
BEFORE_EOL = date(2027, 1, 15)      # inside regular support
IN_LTS = date(2029, 1, 15)          # after 2028-08-09, before 2030-06-30
PAST_LTS = date(2030, 7, 1)         # after all support has ended
REGULAR_END = date(2028, 8, 9)
LTS_END = date(2030, 6, 30)

APT_SAMPLE = """\
Reading package lists... Done
The following packages will be upgraded:
  curl libcurl4
2 upgraded, 0 newly installed, 0 to remove and 0 not upgraded.
Inst curl [7.88.1-10+deb12u8] (8.4.0-2 trixie-security [amd64])
Inst libcurl4 [7.88.1-10+deb12u8] (8.4.0-2 trixie [amd64])
Inst vim [2:9.0.1378-2] (2:9.1.0016-1 trixie [amd64])
Conf curl (8.4.0-2 trixie-security [amd64])
"""

SECURITY_PACKAGES = """\
Package: curl
Version: 8.4.0-2

Package: openssl
Version: 3.0.13-1
"""

NON_SECURITY_PACKAGES = """\
Package: vim
Version: 2:9.1.0016-1
"""


def load_health():
    # afo-health has no .py extension, so spec_from_file_location cannot
    # infer a loader; supply SourceFileLoader explicitly.
    loader = SourceFileLoader("afo_health", str(HEALTH_PATH))
    spec = importlib.util.spec_from_loader("afo_health", loader)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


health = load_health()


class DiskThresholdTests(unittest.TestCase):
    def test_below_warn_is_ok(self):
        result = health.disk_status(1000, 799)
        self.assertEqual(result["status"], "ok")
        self.assertAlmostEqual(result["percent_used"], 79.9)

    def test_exactly_warn_boundary_is_warning(self):
        result = health.disk_status(1000, 800)
        self.assertEqual(result["status"], "warning")
        self.assertEqual(result["percent_used"], 80.0)

    def test_just_below_crit_is_warning(self):
        result = health.disk_status(1000, 899)
        self.assertEqual(result["status"], "warning")

    def test_exactly_crit_boundary_is_critical(self):
        result = health.disk_status(1000, 900)
        self.assertEqual(result["status"], "critical")
        self.assertEqual(result["percent_used"], 90.0)

    def test_full_disk_is_critical(self):
        result = health.disk_status(1000, 1000)
        self.assertEqual(result["status"], "critical")

    def test_zero_total_is_unknown_not_crash(self):
        result = health.disk_status(0, 0)
        self.assertEqual(result["status"], "unknown")
        self.assertIsNone(result["percent_used"])


class SupportWindowTests(unittest.TestCase):
    def test_regular_phase_before_eol(self):
        result = health.support_status(BEFORE_EOL)
        self.assertEqual(result["phase"], "regular")
        self.assertEqual(result["days_to_regular_support_end"],
                         (REGULAR_END - BEFORE_EOL).days)
        self.assertEqual(result["days_to_lts_end"],
                         (LTS_END - BEFORE_EOL).days)
        self.assertGreater(result["days_to_regular_support_end"], 0)
        self.assertGreater(result["days_to_lts_end"], 0)

    def test_regular_end_date_is_2028_08_09(self):
        result = health.support_status(BEFORE_EOL)
        self.assertEqual(result["regular_support_end"], "2028-08-09")
        self.assertEqual(result["lts_end"], "2030-06-30")

    def test_last_day_of_regular_support(self):
        result = health.support_status(REGULAR_END)
        self.assertEqual(result["phase"], "regular")
        self.assertEqual(result["days_to_regular_support_end"], 0)

    def test_lts_phase_after_regular_end(self):
        result = health.support_status(IN_LTS)
        self.assertEqual(result["phase"], "lts")
        self.assertLess(result["days_to_regular_support_end"], 0)
        self.assertGreater(result["days_to_lts_end"], 0)

    def test_past_lts_end_is_ended_with_negative_days(self):
        result = health.support_status(PAST_LTS)
        self.assertEqual(result["phase"], "ended")
        self.assertEqual(result["days_to_regular_support_end"],
                         (REGULAR_END - PAST_LTS).days)
        self.assertEqual(result["days_to_lts_end"],
                         (LTS_END - PAST_LTS).days)
        self.assertLess(result["days_to_lts_end"], 0)

    def test_last_day_of_lts(self):
        result = health.support_status(LTS_END)
        self.assertEqual(result["phase"], "lts")
        self.assertEqual(result["days_to_lts_end"], 0)


class PendingUpdatesTests(unittest.TestCase):
    def test_parse_inst_lines(self):
        parsed = health.parse_apt_upgrade_simulation(APT_SAMPLE)
        self.assertEqual(parsed, [
            ("curl", "8.4.0-2"),
            ("libcurl4", "8.4.0-2"),
            ("vim", "2:9.1.0016-1"),
        ])

    def test_parse_ignores_non_inst_lines(self):
        self.assertEqual(health.parse_apt_upgrade_simulation(
            "Reading package lists... Done\n0 upgraded.\n"), [])

    def test_counts_total_and_security_subset(self):
        with tempfile.TemporaryDirectory() as tmp:
            lists = Path(tmp)
            (lists / "deb.debian.org_debian_dists_trixie-security_main_binary-amd64_Packages").write_text(SECURITY_PACKAGES)
            (lists / "deb.debian.org_debian_dists_trixie_main_binary-amd64_Packages").write_text(NON_SECURITY_PACKAGES)
            result = health.pending_updates(APT_SAMPLE, lists_dir=str(lists))
        self.assertEqual(result["status"], "warning")
        self.assertEqual(result["total"], 3)
        # Only curl's candidate version is offered by a security list.
        self.assertEqual(result["security"], 1)

    def test_no_upgrades_is_ok(self):
        with tempfile.TemporaryDirectory() as tmp:
            result = health.pending_updates("0 upgraded.\n",
                                            lists_dir=tmp)
        self.assertEqual(result["status"], "ok")
        self.assertEqual(result["total"], 0)
        self.assertEqual(result["security"], 0)

    def test_missing_lists_dir_means_security_unknown_not_zero(self):
        result = health.pending_updates(APT_SAMPLE,
                                        lists_dir="/nonexistent/apt-lists")
        self.assertEqual(result["total"], 3)
        self.assertIsNone(result["security"])
        self.assertIn("unknown", result["detail"])

    def test_apt_failure_is_unknown(self):
        original = health._run_apt_simulation
        try:
            health._run_apt_simulation = lambda: None
            result = health.pending_updates(lists_dir="/nonexistent")
        finally:
            health._run_apt_simulation = original
        self.assertEqual(result["status"], "unknown")
        self.assertIsNone(result["total"])
        self.assertIsNone(result["security"])


class BackupMarkerTests(unittest.TestCase):
    def test_missing_marker_reported_honestly(self):
        with tempfile.TemporaryDirectory() as tmp:
            result = health.backup_status(
                [str(Path(tmp) / "no-such-marker")],
                now=datetime(2027, 1, 15, tzinfo=timezone.utc))
        self.assertEqual(result["status"], "absent")
        self.assertIsNone(result["last_backup"])
        self.assertIsNone(result["age_days"])
        self.assertIsNone(result["marker"])
        self.assertIn("no backup", result["detail"].lower())

    def test_present_marker_reports_age(self):
        with tempfile.TemporaryDirectory() as tmp:
            marker = Path(tmp) / "backup-marker"
            marker.write_text("2027-01-10T12:00:00+00:00\ndeja-dup\n")
            result = health.backup_status(
                [str(marker)],
                now=datetime(2027, 1, 15, 12, 0, tzinfo=timezone.utc))
        self.assertEqual(result["status"], "present")
        self.assertEqual(result["last_backup"], "2027-01-10T12:00:00+00:00")
        self.assertEqual(result["age_days"], 5)
        self.assertEqual(result["marker"], str(marker))

    def test_newest_of_two_markers_wins(self):
        with tempfile.TemporaryDirectory() as tmp:
            old = Path(tmp) / "old-marker"
            new = Path(tmp) / "new-marker"
            old.write_text("2026-12-01T00:00:00+00:00\n")
            new.write_text("2027-01-14T00:00:00+00:00\n")
            result = health.backup_status(
                [str(old), str(new)],
                now=datetime(2027, 1, 15, tzinfo=timezone.utc))
        self.assertEqual(result["marker"], str(new))
        self.assertEqual(result["age_days"], 1)

    def test_unreadable_timestamp_still_present(self):
        with tempfile.TemporaryDirectory() as tmp:
            marker = Path(tmp) / "backup-marker"
            marker.write_text("not-a-date\n")
            result = health.backup_status([str(marker)])
        self.assertEqual(result["status"], "present")
        self.assertIsNone(result["last_backup"])


class AfoComponentTests(unittest.TestCase):
    def test_versions_from_temp_dirs(self):
        with tempfile.TemporaryDirectory() as tmp:
            share = Path(tmp) / "afo"
            (share / "afo-shield").mkdir(parents=True)
            (share / "afo-shield" / "version").write_text("1.2.0\n")
            (share / "afo-store").mkdir()
            (share / "afo-store" / "version").write_text("0.3.1\n")
            (share / "afo-welcome").mkdir()  # no version file
            release = Path(tmp) / "afo-release"
            release.write_text('NAME="All For One"\nVERSION_ID="0.1"\n')
            components = health.afo_components(str(share), str(release))
        by_name = {c["name"]: c["version"] for c in components}
        self.assertEqual(by_name["all-for-one"], "0.1")
        self.assertEqual(by_name["afo-shield"], "1.2.0")
        self.assertEqual(by_name["afo-store"], "0.3.1")
        self.assertEqual(by_name["afo-welcome"], "unknown")

    def test_no_components_found(self):
        with tempfile.TemporaryDirectory() as tmp:
            components = health.afo_components(
                str(Path(tmp) / "no-share"),
                str(Path(tmp) / "no-release"))
        self.assertEqual(components, [])


class ReportTests(unittest.TestCase):
    def _collect(self, **kwargs):
        defaults = dict(
            today=BEFORE_EOL,
            disk_paths=[],
            apt_output="0 upgraded.\n",
            lists_dir="/nonexistent/apt-lists",
            share_dir="/nonexistent/afo-share",
            release_file="/nonexistent/afo-release",
            marker_paths=["/nonexistent/backup-marker"],
            now=datetime(2027, 1, 15, tzinfo=timezone.utc),
        )
        defaults.update(kwargs)
        return health.collect(**defaults)

    def test_json_output_is_valid(self):
        report = self._collect()
        text = json.dumps(report, indent=2, sort_keys=True)
        parsed = json.loads(text)
        self.assertEqual(parsed["tool"], "afo-health")
        self.assertIn("disk", parsed)
        self.assertIn("support", parsed)
        self.assertIn("pending_updates", parsed)
        self.assertIn("afo_components", parsed)
        self.assertIn("backup", parsed)
        self.assertIn("overall", parsed)

    def test_overall_ok_when_everything_clean(self):
        with tempfile.TemporaryDirectory() as tmp:
            marker = Path(tmp) / "backup-marker"
            marker.write_text("2027-01-14T00:00:00+00:00\n")
            report = self._collect(marker_paths=[str(marker)])
        self.assertEqual(report["overall"], "ok")

    def test_overall_warning_when_backup_absent(self):
        # Backup absent alone is a warning (user must back up).
        report = self._collect()
        self.assertEqual(report["overall"], "warning")

    def test_overall_critical_when_support_ended(self):
        report = self._collect(today=PAST_LTS)
        self.assertEqual(report["overall"], "critical")
        self.assertEqual(report["support"]["phase"], "ended")

    def test_overall_warning_in_lts_phase(self):
        report = self._collect(today=IN_LTS)
        self.assertEqual(report["overall"], "warning")
        self.assertEqual(report["support"]["phase"], "lts")

    def test_text_format_mentions_key_sections(self):
        report = self._collect()
        text = health.format_text(report)
        for needle in ("Disk:", "Support window", "Pending updates:",
                       "AFO components:", "Backup:"):
            self.assertIn(needle, text)

    def test_cli_json_runs_and_parses(self):
        result = subprocess.run(
            [sys.executable, str(HEALTH_PATH), "--json"],
            text=True, capture_output=True, check=False, timeout=180,
        )
        self.assertIn(result.returncode, (0, 1, 2))
        parsed = json.loads(result.stdout)
        self.assertEqual(parsed["tool"], "afo-health")
        self.assertIn(parsed["overall"], ("ok", "warning", "critical"))

    def test_cli_text_runs(self):
        result = subprocess.run(
            [sys.executable, str(HEALTH_PATH)],
            text=True, capture_output=True, check=False, timeout=180,
        )
        self.assertIn(result.returncode, (0, 1, 2))
        self.assertIn("All For One health check", result.stdout)


if __name__ == "__main__":
    unittest.main()
