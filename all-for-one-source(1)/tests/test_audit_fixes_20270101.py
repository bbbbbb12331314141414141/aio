"""Regression tests for 2027-01-01 finish-up audit fixes D1/D2/D4/D5.

D1 duplicate APT sources in live image, D2 Settings applyAppearance
silent no-op, D4 empty /etc/hosts, D5 safe-graphics LUKS entry.
"""
import os
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
INC = ROOT / "build/common/includes.chroot"
AFTER = ROOT / "build/common/includes.chroot_after_packages"


class TestAptSourcesLiveFix(unittest.TestCase):
    def test_no_after_packages_dir(self):
        # live-build allows only one of includes.chroot /
        # includes.chroot_after_packages; D1 fix is the live-config
        # component + 0230 hook, not an after-packages tree.
        self.assertFalse(
            (ROOT / "build/common/includes.chroot_after_packages").exists())

    def test_live_config_component(self):
        comp = INC / "usr/lib/live/config/1150-afo-apt-hosts"
        self.assertTrue(comp.is_file())
        self.assertTrue(os.access(comp, os.X_OK))
        text = comp.read_text()
        self.assertIn("debian.sources", text)
        self.assertIn("/etc/hosts", text)
        subprocess.run(["sh", "-n", str(comp)], check=True)


class TestHostsHostname(unittest.TestCase):
    def test_shipped_hosts_and_hostname(self):
        for base in (INC,):
            hosts = (base / "etc/hosts").read_text()
            self.assertIn("127.0.0.1 localhost", hosts)
            self.assertIn("127.0.1.1 all-for-one", hosts)
            self.assertEqual(
                (base / "etc/hostname").read_text().strip(), "all-for-one")

    def test_target_verify_populates_empty_hosts(self):
        text = (INC / "usr/libexec/afo-target-verify").read_text()
        self.assertIn("Populate /etc/hosts if empty", text)
        # Never execute as a nologin service user (comments may
        # recount the 2026-12-19 incident; code must not).
        code = "\n".join(
            line for line in text.splitlines()
            if not line.lstrip().startswith("#"))
        self.assertNotIn("runuser", code)


class TestSettingsAppearance(unittest.TestCase):
    def test_qml_else_status(self):
        for rel in ("desktop/afo-settings/Main.qml",
                    "build/common/includes.chroot/usr/share/afo/"
                    "afo-settings/Main.qml"):
            text = (ROOT / rel).read_text()
            self.assertIn("cannot apply the desktop theme yet", text, rel)

    def test_shipped_binaries_contain_apply_appearance(self):
        for rel in ("build/common/includes.chroot/usr/lib/afo/afo-settings",
                    "build/arm64/includes.chroot/usr/lib/afo/afo-settings"):
            data = (ROOT / rel).read_bytes()
            self.assertIn(b"applyAppearance", data, rel)


class TestSafeGraphicsLuks(unittest.TestCase):
    def test_no_hardcoded_fallback_and_crypt_params(self):
        text = (INC / "etc/grub.d/41_afo_safe_graphics").read_text()
        self.assertNotIn("echo /dev/sda2", text)
        self.assertIn("cryptdevice=UUID=", text)
        self.assertIn("insmod luks2", text)
        self.assertIn("/etc/crypttab", text)
        subprocess.run(
            ["sh", "-n", str(INC / "etc/grub.d/41_afo_safe_graphics")],
            check=True)


if __name__ == "__main__":
    unittest.main()
