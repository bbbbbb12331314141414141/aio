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
        self.assertIn("rm -f /etc/nologin", body)
        self.assertIn("/etc/shadow", body)
        cleanup = (INC / "etc/calamares/modules/shellprocess-targetcleanup.conf").read_text()
        self.assertIn("afo-target-verify", cleanup)
        self.assertIn("/var/lib/sddm/state.conf", cleanup)
        self.assertIn("plasmax11.desktop", cleanup)

    def test_freshclam_first_download_timeout(self):
        unit = (INC / "etc/systemd/system/afo-shield-freshclam.service").read_text()
        self.assertIn("TimeoutStartSec=15min", unit)


if __name__ == "__main__":
    unittest.main()
