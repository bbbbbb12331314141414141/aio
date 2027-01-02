"""Regression: afo-target-verify must repair, not break, installs.

2026-12-19, dbus-fix ISO bacd1700, Adrian's VMware install:
Calamares "Installation Failed", afo-target-verify exit 1:
  runuser: failed to execute test: Permission denied
  afo-target-verify: messagebus cannot read /etc/machine-id
  afo-target-verify: pwck reports issues

The chmod repair had worked; the check was impossible:
messagebus's shell is /usr/sbin/nologin, so runuser can never
execute `test` as that user. pwck noise is benign stock Debian
(missing spool dirs). These tests simulate a target root with the
0660 machine-id etc. and pin: exit 0, modes repaired, no runuser.
"""

import os
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
VERIFY = ROOT / "build/common/includes.chroot/usr/libexec/afo-target-verify"
DESKTOP_LIST = ROOT / "build/common/packages/desktop.list.chroot"
PIN_BEFORE = (ROOT / "build/common/includes.chroot_before_packages"
              / "etc/apt/preferences.d/afo-no-discover")
PIN_IMAGE = (ROOT / "build/common/includes.chroot"
             / "etc/apt/preferences.d/afo-no-discover")


def mode(p):
    return stat.S_IMODE(os.stat(p).st_mode)


class TargetVerifyTest(unittest.TestCase):
    def make_target(self, machine_id_mode=0o660, machine_id="abc123\n"):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        r = Path(td.name)
        (r / "etc").mkdir()
        (r / "etc/skel").mkdir()
        (r / "home/adrian").mkdir(parents=True)
        (r / "bin").mkdir()
        (r / "bin/bash").write_text("#!/bin/sh\n")
        os.chmod(r / "bin/bash", 0o755)
        (r / "etc/passwd").write_text(
            "root:x:0:0:root:/root:/bin/bash\n"
            "messagebus:x:990:990:System Message Bus:/nonexistent:"
            "/usr/sbin/nologin\n"
            "adrian:x:1000:1000:Adrian:/home/adrian:/bin/bash\n")
        (r / "etc/shadow").write_text(
            "root:*:20797:0:99999:7:::\n"
            "messagebus:!*:20798::::::\n"
            "adrian:$y$j9T$hash:20798:0:99999:7:::\n")
        (r / "etc/group").write_text("root:x:0:\nadrian:x:1000:\n")
        (r / "etc/gshadow").write_text("root:*::\nadrian:!::\n")
        (r / "etc/machine-id").write_text(machine_id)
        os.chmod(r / "etc/machine-id", machine_id_mode)
        (r / "etc/hosts").write_text("127.0.0.1 localhost\n")
        os.chmod(r / "etc/hosts", 0o660)
        (r / "etc/os-release").write_text('NAME="All For One"\n')
        os.chmod(r / "etc/os-release", 0o640)
        (r / "etc/sudoers").write_text("root ALL=(ALL) ALL\n")
        os.chmod(r / "etc/sudoers", 0o660)
        (r / "etc/debian_chroot").write_text("afo\n")
        # Login path fixture (2026-12-25 greeter-paints-login-fails
        # audit): default session file with runnable Exec, shells.
        (r / "usr/share/xsessions").mkdir(parents=True)
        (r / "usr/share/xsessions/plasmax11.desktop").write_text(
            "[Desktop Entry]\nExec=/usr/bin/startplasma-x11\n")
        (r / "usr/bin").mkdir(parents=True)
        (r / "usr/bin/startplasma-x11").write_text("#!/bin/sh\n")
        os.chmod(r / "usr/bin/startplasma-x11", 0o755)
        (r / "etc/shells").write_text("/bin/bash\n/usr/sbin/nologin\n")
        return r

    def run_verify(self, r):
        env = dict(os.environ, AFO_TARGET_ROOT=str(r))
        return subprocess.run(["sh", str(VERIFY)], env=env,
                              capture_output=True, text=True)

    def test_0660_machine_id_repaired_install_succeeds(self):
        r = self.make_target()
        p = self.run_verify(r)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertEqual(mode(r / "etc/machine-id"), 0o644)
        self.assertEqual(mode(r / "etc/hosts"), 0o644)
        self.assertEqual(mode(r / "etc/os-release"), 0o644)
        self.assertEqual(mode(r / "etc/passwd"), 0o644)
        self.assertEqual(mode(r / "etc/shadow"), 0o640)
        self.assertEqual(mode(r / "etc/sudoers"), 0o440)
        self.assertFalse((r / "etc/debian_chroot").exists())
        link = r / "var/lib/dbus/machine-id"
        self.assertTrue(link.is_symlink())
        self.assertEqual(os.readlink(link), "/etc/machine-id")

    def test_no_runuser_nologin_check(self):
        code = "\n".join(l for l in VERIFY.read_text().splitlines()
                         if not l.lstrip().startswith("#"))
        self.assertNotIn("runuser", code)

    def test_pwck_never_fatal(self):
        # pwck only runs on a real target (ROOT empty); in source it
        # must be warning-only, never setting fail.
        src = VERIFY.read_text()
        pwck_block = src[src.index("pwck -r"):]
        self.assertNotIn("fail=1", pwck_block)


class PackageManifestTest(unittest.TestCase):
    def packages(self):
        pkgs = set()
        for line in DESKTOP_LIST.read_text().splitlines():
            line = line.strip()
            if line and not line.startswith("#"):
                pkgs.add(line)
        return pkgs

    def test_discover_absent_and_pinned(self):
        self.assertNotIn("plasma-discover", self.packages())
        for pin in (PIN_BEFORE, PIN_IMAGE):
            self.assertTrue(pin.exists(), pin)
            text = pin.read_text()
            self.assertIn("plasma-discover", text)
            self.assertIn("Pin-Priority: -1", text)

    def test_dolphin_absent_and_pinned(self):
        # Adrian, 2026-12-20: no Dolphin on the install ISO;
        # AFO Files is the file manager and default folder handler.
        self.assertNotIn("dolphin", self.packages())
        for rel in ("includes.chroot_before_packages", "includes.chroot"):
            pin = (ROOT / "build/common" / rel
                   / "etc/apt/preferences.d/afo-no-dolphin")
            self.assertTrue(pin.exists(), pin)
            text = pin.read_text()
            self.assertIn("dolphin", text)
            self.assertIn("Pin-Priority: -1", text)
        hook = (ROOT / "build/common/hooks/live"
                / "0230-afo-permissions.hook.chroot").read_text()
        self.assertIn('fail "dolphin still installed"', hook)
        mime = (ROOT / "build/common/includes.chroot/etc/xdg"
                / "mimeapps.list").read_text()
        self.assertIn("inode/directory=afo-files.desktop", mime)
        entry = (ROOT / "build/common/includes.chroot/usr/share"
                 / "applications/afo-files.desktop").read_text()
        self.assertIn("MimeType=inode/directory;", entry)

    def test_plasma_welcome_absent_and_pinned(self):
        self.assertNotIn("plasma-welcome", self.packages())
        for rel in ("includes.chroot_before_packages", "includes.chroot"):
            pin = (ROOT / "build/common" / rel
                   / "etc/apt/preferences.d/afo-no-plasma-welcome")
            self.assertTrue(pin.exists(), pin)
            self.assertIn("Pin-Priority: -1", pin.read_text())
        hook = (ROOT / "build/common/hooks/live"
                / "0230-afo-permissions.hook.chroot").read_text()
        self.assertIn('fail "plasma-welcome still installed"', hook)
        # AFO Welcome remains the first-run experience.
        self.assertTrue((ROOT / "build/common/includes.chroot/etc/xdg"
                         / "autostart/afo-welcome.desktop").exists())

    def test_live_user_branded_afo(self):
        conf = (ROOT / "build/common/includes.chroot/etc/live"
                / "config.conf.d/afo-live-user.conf").read_text()
        self.assertIn('LIVE_USER_FULLNAME="AFO Live User"', conf)
        self.assertIn('LIVE_USERNAME="user"', conf)
        self.assertIn('LIVE_HOSTNAME="all-for-one"', conf)
        avatar = (ROOT / "build/common/includes.chroot/var/lib"
                  / "AccountsService/users/user").read_text()
        self.assertIn("afo-emblem.png", avatar)

    def test_power_profiles_daemon_present_and_nonblocking(self):
        services = (ROOT / "build/common/packages"
                    / "services.list.chroot").read_text()
        self.assertIn("\npower-profiles-daemon\n", services)
        self.assertIn("\nupower\n", services)
        dropin = (ROOT / "build/common/includes.chroot/etc/systemd"
                  / "system/power-profiles-daemon.service.d/afo.conf")
        text = dropin.read_text()
        self.assertIn("After=dbus.service", text)
        self.assertIn("TimeoutStartSec=15s", text)

    def test_tools_preinstalled(self):
        pkgs = self.packages()
        for pkg in ("libreoffice", "vlc", "ark", "okular",
                    "kde-spectacle", "ghostwriter"):
            self.assertIn(pkg, pkgs)


class FlathubTest(unittest.TestCase):
    def test_flathub_remote_shipped_with_gpg_key(self):
        repo = (ROOT / "build/common/includes.chroot/etc/flatpak"
                / "remotes.d/flathub.flatpakrepo")
        self.assertTrue(repo.exists())
        text = repo.read_text()
        self.assertIn("Url=https://dl.flathub.org/repo/", text)
        self.assertIn("GPGKey=", text)
        hook = (ROOT / "build/common/hooks/live"
                / "0230-afo-permissions.hook.chroot").read_text()
        self.assertIn("flatpak remote-add --system", hook)
        services = (ROOT / "build/common/packages"
                    / "services.list.chroot").read_text()
        self.assertIn("\nflatpak\n", services)


class ClamavBootTest(unittest.TestCase):
    def test_clamd_enabled_freshclam_timer_only(self):
        hook = (ROOT / "build/common/hooks/live"
                / "0210-afo-security.hook.chroot").read_text()
        enable = hook[hook.index("systemctl enable"):]
        enable = enable[:enable.index("\n\n")]
        for unit in ("clamav-daemon.service",
                     "afo-shield-onaccess.service",
                     "afo-shield-freshclam.timer",
                     "afo-shield-signatures.timer"):
            self.assertIn(unit, enable)
        # 2026-12-24: freshclam service not boot-enabled (held
        # graphical.target behind 15min download).
        self.assertNotIn("afo-shield-freshclam.service", enable.split("systemctl disable")[0])
        self.assertIn("systemctl disable afo-shield-freshclam.service", hook)
        self.assertIn("systemctl disable afo-shield-signatures.service", hook)
        self.assertIn("afo-shield-freshclam-run.sh", hook)
        fresh = (ROOT / "build/common/includes.chroot/etc/systemd"
                 / "system/afo-shield-freshclam.service").read_text()
        self.assertNotIn("WantedBy=multi-user.target", fresh)
        self.assertIn("/run/clamav", fresh)
        self.assertIn("afo-shield-freshclam-run.sh update", fresh)
        wrapper = (ROOT / "build/common/includes.chroot/usr/share"
                   / "afo-shield/scripts/afo-shield-freshclam-run.sh"
                   ).read_text()
        self.assertIn("start clamav-daemon.service", wrapper)
        # Bootstrap: condition-gated, retrying, never boot-enabled.
        boot = (ROOT / "build/common/includes.chroot/etc/systemd"
                / "system/afo-shield-signatures.service").read_text()
        self.assertIn("ConditionPathExistsGlob=|!/var/lib/clamav/", boot)
        self.assertIn("Restart=on-failure", boot)
        self.assertNotIn("WantedBy=multi-user.target", boot)
        timer = (ROOT / "build/common/includes.chroot/etc/systemd"
                 / "system/afo-shield-signatures.timer").read_text()
        self.assertIn("OnBootSec=1min", timer)
        self.assertNotIn("\nRandomizedDelaySec=", timer)
        dropin = (ROOT / "build/common/includes.chroot/etc/systemd"
                  / "system/clamav-daemon.service.d"
                  / "afo-restart.conf").read_text()
        self.assertIn("Restart=on-failure", dropin)
        # Daemon pulls the bootstrap in parallel at boot; ordering
        # after it would block the greeter behind the download.
        self.assertIn("Wants=afo-shield-signatures.service", dropin)
        self.assertNotIn("After=afo-shield-signatures", dropin)


class SilentAntivirusTest(unittest.TestCase):
    def test_no_shield_gui_autostart(self):
        # Adrian, 2026-12-19: antivirus silent — service at startup,
        # NOT the program. No Shield GUI autostart/popup/tray nag.
        autostart = (ROOT / "build/common/includes.chroot/etc/xdg"
                     / "autostart")
        names = sorted(p.name for p in autostart.iterdir())
        self.assertEqual(names, ["afo-welcome.desktop"])
        for p in autostart.iterdir():
            text = p.read_text()
            self.assertNotIn("afo-security", text)
            self.assertNotIn("shield", text.lower())


if __name__ == "__main__":
    unittest.main()


class LoginFailureAuditTest(TargetVerifyTest):
    """2026-12-25: greeter paints but login fails — each mode."""

    def test_missing_session_file_fails_loudly(self):
        r = self.make_target()
        (r / "usr/share/xsessions/plasmax11.desktop").unlink()
        p = self.run_verify(r)
        self.assertEqual(p.returncode, 1)
        self.assertIn("plasmax11 session file missing", p.stderr)

    def test_stale_remembered_session_reset(self):
        r = self.make_target()
        (r / "var/lib/sddm").mkdir(parents=True)
        (r / "var/lib/sddm/state.conf").write_text(
            "[Last]\nSession=plasmawayland-gone\n")
        p = self.run_verify(r)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn("Session=plasmax11",
                      (r / "var/lib/sddm/state.conf").read_text())

    def test_live_autologin_stripped_when_user_removed(self):
        r = self.make_target()
        (r / "etc/sddm.conf.d").mkdir()
        (r / "etc/sddm.conf.d/10-afo.conf").write_text(
            "[Autologin]\nUser=user\nSession=plasmax11\n")
        p = self.run_verify(r)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertNotIn("User=user",
                         (r / "etc/sddm.conf.d/10-afo.conf").read_text())

    def test_expired_account_and_keyboard_mode(self):
        r = self.make_target()
        shadow = (r / "etc/shadow").read_text().replace(
            "adrian:$y$j9T$hash:20798:0:99999:7:::",
            "adrian:$y$j9T$hash:20798:0:99999:7::1:")
        (r / "etc/shadow").write_text(shadow)
        (r / "etc/default").mkdir()
        (r / "etc/default/keyboard").write_text('XKBLAYOUT="us"\n')
        os.chmod(r / "etc/default/keyboard", 0o660)
        p = self.run_verify(r)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn("account expired", p.stderr)
        self.assertEqual(mode(r / "etc/default/keyboard"), 0o644)


class WelcomeInstallGatingTest(unittest.TestCase):
    def test_install_button_live_only(self):
        # Adrian 2026-12-24: installed first boot Welcome must not
        # show Install All For One; live session keeps it.
        for rel in ("desktop/afo-welcome/Main.qml",
                    "build/common/includes.chroot/usr/share/afo/"
                    "afo-welcome/Main.qml"):
            qml = (ROOT / rel).read_text()
            self.assertIn("liveSession", qml, rel)
            self.assertIn('"/proc/cmdline"', qml, rel)
            self.assertIn('"boot=live"', qml, rel)
            btn = qml[qml.index('objectName: "installButton"'):]
            self.assertIn("visible: root.liveSession", btn[:200], rel)
