"""Phase D/E production wiring into build/common/includes.chroot.

Pins: tools/daemon/unit/policy/docs installed identical to source,
executable, arch-independent scripts (no ELF), afo-daemon shipped
DISABLED (prototype, no D-Bus binding, no afo-daemon user yet),
polkit auth_admin with the pre-existing org.allforone.policy intact,
branding-updater allowlist covering the new tools/docs while
explicitly rejecting daemon+polkit, prepare-live-build.sh verifying
the copy, and the 0240 hook failing loudly on a broken fake root.
No ISO build, no QEMU, no APT source added anywhere here.
"""

import importlib.machinery
import importlib.util
import os
import shutil
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
INC = ROOT / "build/common/includes.chroot"
HOOK = ROOT / "build/common/hooks/live/0240-afo-production.hook.chroot"

# source -> installed path (relative to image root), executable?
COPIES = {
    "system/afo-update/afo-update": ("usr/local/bin/afo-update", True),
    "system/afo-update/afo-owned-files":
        ("usr/local/bin/afo-owned-files", True),
    "system/afo-recovery/afo-upgrade-snapshot":
        ("usr/local/bin/afo-upgrade-snapshot", True),
    "system/afo-update/afo-branding-update":
        ("usr/local/bin/afo-branding-update", True),
    "system/afo-daemon/afo_daemon.py":
        ("usr/lib/afo/afo-daemon/afo_daemon.py", True),
    "system/afo-daemon/afo-daemon":
        ("usr/lib/afo/afo-daemon/afo-daemon", True),
    "system/afo-daemon/README.md":
        ("usr/lib/afo/afo-daemon/README.md", False),
    "system/afo-daemon/afo-daemon.service":
        ("etc/systemd/system/afo-daemon.service", False),
    "system/afo-daemon/org.allforone.daemon.policy":
        ("usr/share/polkit-1/actions/org.allforone.daemon.policy", False),
    "LICENSE.md": ("usr/share/afo/LICENSE.md", False),
    "SECURITY.md": ("usr/share/afo/SECURITY.md", False),
    "docs/development/AFO_DAEMON.md":
        ("usr/share/doc/afo/AFO_DAEMON.md", False),
}


def load_branding():
    loader = importlib.machinery.SourceFileLoader(
        "afo_branding_update",
        str(ROOT / "system/afo-update/afo-branding-update"))
    spec = importlib.util.spec_from_loader("afo_branding_update", loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


class InstalledPayloadTests(unittest.TestCase):
    def test_copies_identical_to_source(self):
        for src, (rel, _exec) in COPIES.items():
            with self.subTest(src=src):
                self.assertEqual((ROOT / src).read_bytes(),
                                 (INC / rel).read_bytes())

    def test_executable_and_readable_modes(self):
        for _src, (rel, executable) in COPIES.items():
            mode = stat.S_IMODE((INC / rel).stat().st_mode)
            with self.subTest(rel=rel):
                self.assertTrue(mode & 0o444, oct(mode))
                if executable:
                    self.assertEqual(mode & 0o555, 0o555, oct(mode))

    def test_no_elf_all_scripts_arch_independent(self):
        # ARM64 safety: every new payload file is script/text, so the
        # common includes tree serves both architectures unchanged.
        for _src, (rel, executable) in COPIES.items():
            data = (INC / rel).read_bytes()
            with self.subTest(rel=rel):
                self.assertNotEqual(data[:4], b"\x7fELF")
                if executable:
                    self.assertTrue(
                        data.startswith(b"#!/usr/bin/env python3")
                        or data.startswith(b"#!/bin/sh"), rel)

    def test_no_apt_sources_in_new_payload(self):
        # Tools may *read/back up* APT sources (snapshot/inventory);
        # none may define one: no deb822 Types:/URIs: source stanza.
        for _src, (rel, _e) in COPIES.items():
            text = (INC / rel).read_text(encoding="utf-8", errors="replace")
            with self.subTest(rel=rel):
                self.assertNotIn("\nTypes: deb", text)
                self.assertNotIn("\nURIs:", text)
        # Nothing new under etc/apt in the common tree from this wiring.
        apt = INC / "etc/apt"
        names = {str(p.relative_to(apt)) for p in apt.rglob("*") if p.is_file()}
        self.assertEqual(names, {
            "apt.conf.d/20afo-auto-upgrades",
            "apt.conf.d/51afo-unattended-upgrades",
            # 2026-12-19: pin blocking plasma-discover (not a source).
            "preferences.d/afo-no-discover",
            # 2026-12-20: pin blocking dolphin (not a source).
            "preferences.d/afo-no-dolphin",
            # 2026-12-20: pin blocking plasma-welcome (not a source).
            "preferences.d/afo-no-plasma-welcome",
        })


class DaemonDisabledTests(unittest.TestCase):
    def test_unit_sandboxed_not_root_real_execstart(self):
        unit = (INC / "etc/systemd/system/afo-daemon.service").read_text()
        for needle in ("User=afo-daemon", "Group=afo-daemon",
                       "ProtectSystem=strict", "ProtectHome=yes",
                       "NoNewPrivileges=yes", "PrivateTmp=yes",
                       "PrivateDevices=yes", "PrivateNetwork=yes",
                       "IPAddressDeny=any", "CapabilityBoundingSet=\n",
                       "MemoryDenyWriteExecute=yes",
                       "ExecStart=/usr/lib/afo/afo-daemon/afo-daemon",
                       "BusName=org.allforone.Daemon",
                       "Documentation=file:/usr/share/doc/afo/AFO_DAEMON.md"):
            self.assertIn(needle, unit)
        self.assertNotIn("User=root", unit)
        self.assertIn("DISABLED", unit)  # documented reason in header
        self.assertTrue((INC / "usr/lib/afo/afo-daemon/afo-daemon").is_file())
        self.assertTrue((INC / "usr/share/doc/afo/AFO_DAEMON.md").is_file())

    def test_no_enablement_anywhere(self):
        for wants in INC.glob("etc/systemd/system/*.wants/*"):
            self.assertNotEqual(wants.name, "afo-daemon.service")
        self.assertFalse(
            (INC / "etc/systemd/system/dbus-org.allforone.Daemon.service")
            .exists())
        calamares = (INC / "etc/calamares/modules/services-systemd.conf"
                     ).read_text()
        self.assertNotIn("afo-daemon", calamares)
        for hook in (ROOT / "build/common/hooks/live").glob("*.hook.chroot"):
            text = hook.read_text()
            self.assertNotIn("systemctl enable afo-daemon", text, hook.name)
            self.assertNotIn("systemctl enable \"$timer\"\n"
                             "afo-daemon", text, hook.name)
        prepare = (ROOT / "scripts/prepare-live-build.sh").read_text()
        self.assertIn("afo-daemon must ship disabled", prepare)


class PolkitTests(unittest.TestCase):
    def test_both_policies_auth_admin_existing_intact(self):
        existing = (INC / "usr/share/polkit-1/actions/"
                    "org.allforone.policy").read_text()
        for action in ("org.allforone.branding-update.apply",
                       "org.allforone.firewall.apply",
                       "org.allforone.shield.admin"):
            self.assertIn('id="%s"' % action, existing)
        daemon = (INC / "usr/share/polkit-1/actions/"
                  "org.allforone.daemon.policy").read_text()
        self.assertEqual(daemon.count(">auth_admin<"), 12)
        # One deliberate yes: branding auto-apply allow_active
        # (Adrian, 2026-12-26); daemon policy remains auth_admin only.
        self.assertIn('id="org.allforone.branding-update.autoapply"',
                      existing)
        self.assertEqual(existing.count(">yes<"), 1)
        self.assertIn("<allow_active>yes</allow_active>", existing)
        self.assertNotIn(">yes<", daemon)
        for text in (existing, daemon):
            self.assertNotIn(">auth_self", text)


class BrandingAllowlistTests(unittest.TestCase):
    def test_new_tools_and_docs_covered_daemon_polkit_rejected(self):
        mod = load_branding()
        for rel in ("usr/local/bin/afo-update",
                    "usr/local/bin/afo-owned-files",
                    "usr/local/bin/afo-upgrade-snapshot",
                    "usr/share/afo/LICENSE.md",
                    "usr/share/afo/SECURITY.md",
                    "usr/share/doc/afo/AFO_DAEMON.md"):
            self.assertTrue(mod.is_allowlisted(rel), rel)
        for rel in ("usr/lib/afo/afo-daemon/afo_daemon.py",
                    "usr/lib/afo/afo-daemon/afo-daemon",
                    "etc/systemd/system/afo-daemon.service",
                    "usr/share/polkit-1/actions/org.allforone.policy",
                    "usr/share/polkit-1/actions/org.allforone.daemon.policy",
                    "etc/apt/sources.list.d/evil.sources",
                    "usr/local/bin/afo-branding-update"):
            self.assertFalse(mod.is_allowlisted(rel), rel)
        doc = (ROOT / "docs/development/AFO_BRAND_UPDATES.md").read_text()
        self.assertIn("explicitly\n  rejected", doc)


class PrepareAndHookTests(unittest.TestCase):
    def test_prepare_copies_wholesale_and_verifies(self):
        prepare = (ROOT / "scripts/prepare-live-build.sh").read_text()
        self.assertIn('cp -R "$root/build/common/includes.chroot/."', prepare)
        self.assertIn('cp "$root"/build/common/hooks/live/*.hook.chroot',
                      prepare)
        for _src, (rel, _e) in COPIES.items():
            if rel == "usr/local/bin/afo-branding-update":
                continue  # verified via wholesale copy + 0240 hook
            self.assertIn(rel, prepare, rel)
        self.assertIn("0240-afo-production.hook.chroot", prepare)

    def make_fake_root(self, tmp):
        fake = Path(tmp) / "root"
        for _src, (rel, _e) in COPIES.items():
            dest = fake / rel
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(INC / rel, dest)
            dest.chmod(0o600)  # scramble: hook must restore
        # Existing policy is not in COPIES (pre-existing); add it.
        rel = "usr/share/polkit-1/actions/org.allforone.policy"
        shutil.copyfile(INC / rel, fake / rel)
        (fake / rel).chmod(0o600)
        # Auto-apply helper (2026-12-26) is checked by the hook too.
        rel = "usr/libexec/afo-branding-autoapply"
        dest = fake / rel
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(INC / rel, dest)
        dest.chmod(0o755)
        return fake

    def run_hook(self, fake):
        return subprocess.run(
            ["sh", str(HOOK)],
            env=dict(os.environ, AFO_PRODUCTION_ROOT=str(fake)),
            capture_output=True, text=True, timeout=60)

    def test_hook_restores_modes_and_creates_dirs(self):
        with tempfile.TemporaryDirectory() as tmp:
            fake = self.make_fake_root(tmp)
            result = self.run_hook(fake)
            self.assertEqual(result.returncode, 0, result.stderr)
            for tool in ("afo-update", "afo-owned-files",
                         "afo-upgrade-snapshot"):
                mode = stat.S_IMODE(
                    (fake / "usr/local/bin" / tool).stat().st_mode)
                self.assertEqual(mode, 0o755, tool)
            self.assertTrue(
                (fake / "var/lib/afo/upgrade/snapshot").is_dir())

    def test_hook_fails_loudly_when_missing_or_enabled(self):
        with tempfile.TemporaryDirectory() as tmp:
            fake = self.make_fake_root(tmp)
            (fake / "usr/local/bin/afo-update").unlink()
            result = self.run_hook(fake)
            self.assertEqual(result.returncode, 1)
            self.assertIn("afo-update", result.stderr)
        with tempfile.TemporaryDirectory() as tmp:
            fake = self.make_fake_root(tmp)
            wants = fake / "etc/systemd/system/multi-user.target.wants"
            wants.mkdir(parents=True)
            (wants / "afo-daemon.service").symlink_to(
                "../afo-daemon.service")
            result = self.run_hook(fake)
            self.assertEqual(result.returncode, 1)
            self.assertIn("disabled", result.stderr)


if __name__ == "__main__":
    unittest.main()
