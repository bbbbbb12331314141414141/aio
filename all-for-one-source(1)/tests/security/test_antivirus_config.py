"""Tests for the AFO Shield antivirus system files.

Validates the AFO-original configs, systemd units and helper scripts
under system/security/antivirus/ without touching the live system:
unit files have the required sections and reference only binaries
that the Debian trixie clamav packages actually ship, configs carry
the AFO on-access settings on top of Debian defaults, and the helper
scripts parse as shell.

Run just this file:
    python3 -m unittest tests.security.test_antivirus_config -v
"""
import configparser
import re
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
AV_DIR = ROOT / "system/security/antivirus"

# Binaries the trixie clamav packages ship (verified 2026-12-11
# against packages.debian.org/trixie/amd64/clamav-daemon/filelist
# and the clamav / clamav-freshclam package pages):
#   clamav-daemon: /usr/sbin/clamd, /usr/sbin/clamonacc,
#                  /usr/lib/systemd/system/clamav-clamonacc.service
#   clamav:        /usr/bin/clamscan
#   clamav-freshclam: /usr/bin/freshclam
#   clamdscan:     /usr/bin/clamdscan (separate package, recommended
#                  by clamav-daemon)
TRIXIE_BINARIES = {
    "/usr/sbin/clamd",
    "/usr/sbin/clamonacc",
    "/usr/bin/clamscan",
    "/usr/bin/clamdscan",
    "/usr/bin/freshclam",
}


def read_unit(path):
    parser = configparser.ConfigParser(interpolation=None)
    # systemd unit keys are case-sensitive; ConfigParser lowercases
    # them by default.
    parser.optionxform = str
    parser.read(path, encoding="utf-8")
    return parser


class AntivirusConfigTests(unittest.TestCase):
    def test_layout_exists(self):
        for rel in (
            "configs/clamd.conf",
            "configs/freshclam.conf",
            "systemd/afo-shield-onaccess.service",
            "systemd/afo-shield-freshclam.service",
            "systemd/afo-shield-freshclam.timer",
            "scripts/afo-shield-ensure-dirs.sh",
            "scripts/afo-shield-set-prevention.sh",
            "README.md",
        ):
            self.assertTrue((AV_DIR / rel).is_file(), f"missing: {rel}")

    def test_onaccess_unit(self):
        unit = read_unit(AV_DIR / "systemd/afo-shield-onaccess.service")
        self.assertIn("Unit", unit)
        self.assertIn("Service", unit)
        self.assertIn("Install", unit)
        self.assertEqual(
            unit["Unit"]["Requires"], "clamav-daemon.service")
        self.assertIn("clamav-daemon.service",
                      unit["Unit"]["After"])
        exec_start = unit["Service"]["ExecStart"]
        self.assertIn("/usr/sbin/clamonacc", exec_start)
        self.assertIn("--move=/var/lib/afo-shield/quarantine", exec_start)
        self.assertEqual(unit["Service"]["User"], "root")
        self.assertEqual(unit["Install"]["WantedBy"],
                         "multi-user.target")
        # The unit must not claim to be Debian's clamav-clamonacc
        # service: it is AFO-original and must not shadow it.
        self.assertNotIn("clamav-clamonacc.service",
                         unit["Unit"].get("Description", ""))

    def test_freshclam_service_and_timer(self):
        service = read_unit(
            AV_DIR / "systemd/afo-shield-freshclam.service")
        self.assertEqual(service["Service"]["Type"], "oneshot")
        self.assertIn("/usr/bin/freshclam",
                      service["Service"]["ExecStart"])
        timer = read_unit(
            AV_DIR / "systemd/afo-shield-freshclam.timer")
        self.assertIn("Timer", timer)
        on_calendar = timer["Timer"]["OnCalendar"]
        # Every 6 hours, not daily: AFO updates more often than
        # Debian's clamav-freshclam-once.timer.
        self.assertIn("00,06,12,18", on_calendar)
        self.assertEqual(timer["Timer"]["Persistent"], "true")
        self.assertEqual(timer["Timer"]["Unit"],
                         "afo-shield-freshclam.service")
        self.assertEqual(timer["Install"]["WantedBy"], "timers.target")

    def test_units_reference_only_shipped_binaries(self):
        for unit_file in (AV_DIR / "systemd").glob("*.service"):
            text = unit_file.read_text(encoding="utf-8")
            for path in re.findall(r"/usr/(?:s?bin)/[A-Za-z0-9_.-]+",
                                   text):
                self.assertIn(
                    path, TRIXIE_BINARIES,
                    f"{unit_file.name} references {path}, which no "
                    f"verified trixie clamav package ships")

    def test_clamd_conf_on_access(self):
        text = (AV_DIR / "configs/clamd.conf").read_text(
            encoding="utf-8")
        self.assertIn("ScanOnAccess yes", text)
        self.assertIn("OnAccessIncludePath /home", text)
        self.assertIn("OnAccessExcludeUname clamav", text)
        # Prevention off by default (documented performance tradeoff).
        self.assertIn("OnAccessPrevention no", text)
        # Debian defaults kept.
        self.assertIn("LocalSocket /run/clamav/clamd.ctl", text)
        self.assertIn("DatabaseDirectory /var/lib/clamav", text)
        self.assertIn("User clamav", text)
        # No directive points at a non-Debian path.
        self.assertNotIn("/usr/local", text)

    def test_freshclam_conf(self):
        text = (AV_DIR / "configs/freshclam.conf").read_text(
            encoding="utf-8")
        self.assertIn("DatabaseDirectory /var/lib/clamav", text)
        self.assertIn("DatabaseMirror database.clamav.net", text)
        self.assertIn("NotifyClamd /etc/clamav/clamd.conf", text)

    def test_helper_scripts_parse(self):
        for script in (AV_DIR / "scripts").glob("*.sh"):
            result = subprocess.run(
                ["sh", "-n", str(script)],
                text=True, capture_output=True, check=False)
            self.assertEqual(result.returncode, 0,
                             f"{script.name} does not parse: "
                             f"{result.stderr}")
            self.assertTrue(
                script.read_text(encoding="utf-8").startswith("#!/bin/sh"),
                f"{script.name} must start with a sh shebang")

    def test_set_prevention_script_contract(self):
        text = (AV_DIR / "scripts/afo-shield-set-prevention.sh").read_text(
            encoding="utf-8")
        self.assertIn("OnAccessPrevention", text)
        self.assertIn("systemctl restart clamav-daemon.service", text)
        # Only yes/no are accepted; anything else exits non-zero.
        self.assertIn('exit 2', text)

    def test_doc_records_manifest_additions(self):
        doc = (ROOT / "docs/security/ANTIVIRUS.md").read_text(
            encoding="utf-8")
        for package in ("clamav", "clamav-daemon", "clamav-freshclam",
                        "clamdscan"):
            self.assertIn(package, doc,
                          f"ANTIVIRUS.md must record {package} for "
                          f"the next image build")
        # clamonacc is not a package: it ships inside clamav-daemon.
        self.assertIn("clamav-daemon", doc)
        self.assertNotRegex(
            doc, r"(?m)^\s*[-*]\s+`?clamonacc`?\s*$",
            "clamonacc must not be listed as a package to install")


if __name__ == "__main__":
    unittest.main()
