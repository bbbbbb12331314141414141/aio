"""Regression: SDDM greeter must not black-screen in VirtualBox.

2026-12-13: installed AMD64 system showed a frozen black screen with
cursor after the Plymouth splash. The greeter ran on Wayland
(DisplayServer=wayland -> kwin_wayland). Greeter and default session both default to X11
(Plasma Wayland remains selectable) (xserver-xorg +
xserver-xorg-video-vmware are in the image).

Also guards the AFO Shield first-boot stall: onaccess must be
condition-skipped until a signature database exists, its socket wait
must be bounded, and freshclam's first download must not be killed
by the 90s default timeout.
"""
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
INC = ROOT / "build/common/includes.chroot"


class TestSddmGreeter(unittest.TestCase):
    def test_greeter_and_default_session_are_x11(self):
        conf = (INC / "etc/sddm.conf.d/10-afo.conf").read_text()
        self.assertIn("DisplayServer=x11", conf)
        self.assertNotIn("\nDisplayServer=wayland", conf)
        self.assertIn("Session=plasmax11", conf)
        self.assertIn("Current=afo", conf)
        dm = (INC / "etc/calamares/modules/displaymanager.conf").read_text()
        self.assertIn('desktopFile: "plasmax11"', dm)
        self.assertIn("/usr/bin/startplasma-x11", dm)

    def test_shield_onaccess_cannot_stall_boot(self):
        for path in [
            INC / "etc/systemd/system/afo-shield-onaccess.service",
            ROOT / "system/security/antivirus/systemd/afo-shield-onaccess.service",
        ]:
            unit = path.read_text()
            self.assertIn("ConditionPathExistsGlob=/var/lib/clamav/main.", unit)
            self.assertIn("TimeoutStartSec=45s", unit)
            self.assertNotIn("while [ ! -S /run/clamav/clamd.ctl ]; do sleep 1; done", unit)

    def test_safe_graphics_defaults(self):
        gfx = (INC / "etc/default/grub.d/afo-graphics.cfg").read_text()
        self.assertIn("GRUB_GFXMODE=800x600", gfx)
        self.assertIn("GRUB_GFXPAYLOAD_LINUX=keep", gfx)
        entry = INC / "etc/grub.d/41_afo_safe_graphics"
        self.assertTrue(entry.exists())
        body = entry.read_text()
        self.assertIn("nomodeset", body)
        self.assertIn("plymouth.enable=0", body)
        self.assertIn("safe graphics", body)
        # 2026-12-15 VMware: entry emitted /boot/vmlinuz, which does
        # not exist on Debian (unversioned symlinks live at /vmlinuz
        # and /initrd.img; real files are versioned). GRUB reported
        # file not found. The generator must probe versioned paths.
        self.assertNotIn("linux /boot/vmlinuz ", body)
        self.assertNotIn("initrd /boot/initrd.img\n", body)
        self.assertIn("/boot/vmlinuz-*", body)
        self.assertIn("/boot/initrd.img-$version", body)
        self.assertIn("make_system_path_relative_to_its_root", body)

    def test_default_session_compositor_package_listed(self):
        # Default session plasmax11 needs kwin_x11 (kwin-x11);
        # it was missing, leaving the X11 session without a WM.
        pkgs = (ROOT / "build/common/packages/desktop.list.chroot").read_text()
        self.assertIn("\nkwin-x11\n", pkgs)
        self.assertIn("\nkwin-wayland\n", pkgs)

    def test_vmware_guest_tools_in_amd64_image(self):
        # 2026-12-15: VMware installed first boot black-with-cursor;
        # open-vm-tools was missing from the image.
        pkgs = (ROOT / "build/amd64/packages/architecture.list.chroot").read_text()
        self.assertIn("\nopen-vm-tools\n", pkgs)
        self.assertIn("\nopen-vm-tools-desktop\n", pkgs)

    def test_target_verify_wired(self):
        script = INC / "usr/libexec/afo-target-verify"
        self.assertTrue(script.exists())
        body = script.read_text()
        self.assertIn('rm -f "$ROOT/etc/nologin"', body)
        self.assertIn("/etc/shadow", body)
        cleanup = (INC / "etc/calamares/modules/shellprocess-targetcleanup.conf").read_text()
        self.assertIn("afo-target-verify", cleanup)
        self.assertIn("/var/lib/sddm/state.conf", cleanup)
        self.assertIn("plasmax11.desktop", cleanup)

    def test_freshclam_first_download_timeout(self):
        unit = (INC / "etc/systemd/system/afo-shield-freshclam.service").read_text()
        self.assertIn("TimeoutStartSec=15min", unit)

    def test_dbus_and_session_stack_listed(self):
        # 2026-12-19 Adrian hypothesis: locked root breaks dbus.
        # Root locked (setRootPassword: false) is normal Debian;
        # dbus system bus runs as messagebus, user bus per-user.
        # Pin the packages so cleanup cannot silently drop them.
        base = (ROOT / "build/common/packages/base.list.chroot").read_text()
        self.assertIn("\ndbus\n", base)
        pkgs = (ROOT / "build/common/packages/desktop.list.chroot").read_text()
        for pkg in ("accountsservice", "sddm", "plasma-workspace"):
            self.assertIn("\n" + pkg + "\n", pkgs)
        users = (INC / "etc/calamares/modules/users.conf").read_text()
        self.assertIn("setRootPassword: false", users)
        self.assertIn("sudoersGroup: sudo", users)
        services = (INC / "etc/calamares/modules/services-systemd.conf").read_text()
        self.assertIn("sddm.service", services)
        # No AFO unit may mask/disable dbus or logind.
        for unit in (INC / "etc/systemd/system").glob("*.service"):
            body = unit.read_text()
            self.assertNotIn("Conflicts=dbus", body, unit.name)
            self.assertNotIn("Conflicts=systemd-logind", body, unit.name)


    def test_machine_id_readable_by_messagebus(self):
        # 2026-12-19 screenshot: dbus.service FAILED on installed
        # system (socket OK), afo-firewall/power-profiles with it,
        # sddm/Xorg running, greeter black. Image shipped
        # /etc/machine-id empty 0660 root:root and no
        # /var/lib/dbus/machine-id; dbus-daemon as messagebus could
        # not read its machine UUID on the target. Pin both repairs.
        hook = (ROOT / "build/common/hooks/live/0230-afo-permissions.hook.chroot").read_text()
        self.assertIn("chmod 0644 \"$ROOT$f\"", hook)
        self.assertIn("/etc/machine-id", hook)
        self.assertIn('ln -sf /etc/machine-id "$ROOT/var/lib/dbus/machine-id"', hook)
        verify = (INC / "usr/libexec/afo-target-verify").read_text()
        self.assertIn('chmod 0644 "$ROOT/etc/machine-id"', verify)
        self.assertIn('ln -sf /etc/machine-id "$ROOT/var/lib/dbus/machine-id"', verify)
        # 2026-12-19 evening: runuser to nologin messagebus broke
        # Adrian's install; readability is verified by mode bits.
        code = "\n".join(l for l in verify.splitlines()
                         if not l.lstrip().startswith("#"))
        self.assertNotIn("runuser", code)
        settings = (ROOT / "installer/calamares/settings.conf").read_text()
        self.assertIn("- machineid", settings)

    def test_vmware_graphics_generic_drivers_no_invalid_snippet(self):
        # 2026-12-20: still black-with-cursor in VMware. Generic
        # drivers were present only transitively; pin them explicit.
        # VMware GPU is SVGA3D/vmwgfx, not host AMD/Intel.
        pkgs = (ROOT / "build/amd64/packages/architecture.list.chroot").read_text()
        for pkg in ("xserver-xorg", "xserver-xorg-video-all",
                    "xserver-xorg-video-vesa", "xserver-xorg-video-fbdev",
                    "libgl1-mesa-dri"):
            self.assertIn("\n" + pkg + "\n", pkgs)
        # 2026-12-24 Adrian's install: that snippet's MatchDriver is
        # invalid in a Device section; Xorg parse-errored, no screens,
        # greeter never painted. Removing it painted greeter+desktop
        # (legacy vmware DDX). No AFO xorg snippet may ship.
        snippet = INC / "etc/X11/xorg.conf.d/20-afo-vmwgfx-modesetting.conf"
        self.assertFalse(snippet.exists())
        xorg_d = INC / "etc/X11/xorg.conf.d"
        if xorg_d.exists():
            for conf in xorg_d.glob("*.conf"):
                self.assertNotIn("MatchDriver", conf.read_text(), conf.name)
        conf = (INC / "etc/sddm.conf.d/10-afo.conf").read_text()
        self.assertIn("LIBGL_ALWAYS_SOFTWARE=1", conf)

    def test_afo_dbus_configs_are_valid_xml(self):
        # Any AFO-shipped dbus policy must parse; invalid XML kills
        # dbus-daemon at startup. (None shipped today; pin anyway.)
        import xml.etree.ElementTree as ET
        for conf in INC.rglob("*.conf"):
            if "dbus-1" in conf.parts:
                ET.parse(conf)


if __name__ == "__main__":
    unittest.main()


class TestSettingsNetworkSound(unittest.TestCase):
    def test_network_and_sound_in_app_real(self):
        # Adrian 2026-12-24: in-app network settings, no placeholders.
        qml = (ROOT / "desktop/afo-settings/Main.qml").read_text()
        self.assertNotIn("In-app network controls are planned", qml)
        self.assertNotIn("In-app sound controls are planned", qml)
        for token in ("networkStatus", "networkAction", "wifi-connect",
                      "forget", "soundStatus", "soundAction"):
            self.assertIn(token, qml)
        backend = (ROOT / "desktop/afo-settings/AfoBackend.cpp").read_text()
        for token in ('"nmcli"', '"pactl"', "IP4.DNS", "IP4.GATEWAY",
                      "device", "wifi"):
            self.assertIn(token, backend)
        inc = (INC / "usr/share/afo/afo-settings/Main.qml").read_text()
        self.assertEqual(qml, inc)

    def test_owned_files_wired_into_installer(self):
        cleanup = (INC / "etc/calamares/modules"
                   / "shellprocess-targetcleanup.conf").read_text()
        self.assertIn("afo-owned-files --output /var/lib/afo/owned-files.txt",
                      cleanup)


class TestSettingsDetailedCategories(unittest.TestCase):
    def test_detailed_categories_real(self):
        qml = (ROOT / "desktop/afo-settings/Main.qml").read_text()
        backend = (ROOT / "desktop/afo-settings/AfoBackend.cpp").read_text()
        for key in ("display", "bluetooth", "power", "users", "datetime",
                    "accessibility", "updates", "security"):
            self.assertIn(f'"{key}"', qml)
        for tool in ("kscreen-doctor", "bluetoothctl", "powerprofilesctl",
                     "upower", "getent", "timedatectl", "localectl",
                     "kreadconfig6", "kwriteconfig6", "firewall-cmd"):
            self.assertIn(tool, backend)
        self.assertIn("systemStatus", qml)
        self.assertNotIn("Planned", qml)
