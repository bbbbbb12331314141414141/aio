"""Calamares branding/settings/module-config tests.

Regression context: ISO 68309a83 shipped a branding.desc with only
componentName/welcomeStyleCalamares/strings, so Calamares 3.3.14
exited before any window with FATAL "key not found: slideshow",
and /etc/calamares/modules/ was empty, so exec modules with no
built-in defaults (unpackfs, displaymanager, bootloader) would
have failed or silently skipped work. These tests pin the
completed branding, the sequence ordering, and the module configs
that must ship in the image. They read source files only; they do
not run Calamares or touch the live-build trees.

Run only this component's tests with:
    python3 -m unittest discover -s tests/installation -v
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BRANDING = ROOT / "installer/calamares/branding/afo"
SETTINGS = ROOT / "installer/calamares/settings.conf"
MODULES = ROOT / "build/common/includes.chroot/etc/calamares/modules"


def load_yaml(path):
    try:
        import yaml
    except ImportError:
        return None
    return yaml.safe_load(path.read_text(encoding="utf-8"))


class BrandingTests(unittest.TestCase):
    def test_branding_has_required_keys(self):
        text = (BRANDING / "branding.desc").read_text(encoding="utf-8")
        for key in (
            "componentName",
            "welcomeStyleCalamares",
            "windowExpanding",
            "windowPlacement",
            "sidebar",
            "navigation",
            "strings",
            "images",
            "style",
            "slideshow",
            "slideshowAPI",
        ):
            self.assertRegex(text, rf"(?m)^{key}:", key)

    def test_branding_parses_and_keeps_afo_strings(self):
        data = load_yaml(BRANDING / "branding.desc")
        if data is None:
            self.skipTest("PyYAML not available")
        self.assertEqual(data["componentName"], "afo")
        self.assertEqual(data["strings"]["productName"], "All For One")
        self.assertEqual(data["strings"]["bootloaderEntryName"], "All For One")
        self.assertEqual(data["slideshow"], "show.qml")

    def test_slideshow_and_images_exist_in_branding_dir(self):
        data = load_yaml(BRANDING / "branding.desc")
        if data is None:
            self.skipTest("PyYAML not available")
        self.assertTrue((BRANDING / data["slideshow"]).is_file())
        for image in data["images"].values():
            self.assertTrue((BRANDING / image).is_file(), image)


class SettingsTests(unittest.TestCase):
    def exec_sequence(self):
        data = load_yaml(SETTINGS)
        if data is None:
            self.skipTest("PyYAML not available")
        for phase in data["sequence"]:
            if "exec" in phase:
                return phase["exec"]
        self.fail("settings.conf has no exec phase")

    def test_settings_parses_as_yaml_with_branding(self):
        data = load_yaml(SETTINGS)
        if data is None:
            self.skipTest("PyYAML not available")
        self.assertEqual(data["branding"], "afo")
        self.assertEqual(data["modules-search"], ["local"])

    def test_exec_sequence_contains_cleanup_modules(self):
        seq = self.exec_sequence()
        for module in (
            "partition",
            "mount",
            "unpackfs",
            "users",
            "removeuser",
            "displaymanager",
            "services-systemd",
            "packages@livecleanup",
            "initramfscfg",
            "initramfs",
            "grubcfg",
            "bootloader",
            "packages@installercleanup",
            "shellprocess@targetcleanup",
            "umount",
        ):
            self.assertIn(module, seq)

    def test_exec_sequence_ordering(self):
        seq = self.exec_sequence()
        before = lambda a, b: self.assertLess(seq.index(a), seq.index(b), f"{a} before {b}")
        before("partition", "mount")
        before("mount", "unpackfs")
        before("users", "removeuser")
        # live-tools diverts update-initramfs: live packages must go first.
        before("packages@livecleanup", "initramfs")
        before("initramfscfg", "initramfs")
        before("grubcfg", "bootloader")
        # Calamares itself is removed only after the last job that
        # might load module files from the live system.
        before("bootloader", "packages@installercleanup")
        before("packages@installercleanup", "umount")


class ModuleConfigTests(unittest.TestCase):
    def test_module_configs_exist_and_parse(self):
        for name in (
            "welcome.conf",
            "partition.conf",
            "mount.conf",
            "unpackfs.conf",
            "fstab.conf",
            "users.conf",
            "removeuser.conf",
            "displaymanager.conf",
            "services-systemd.conf",
            "packages-livecleanup.conf",
            "packages-installercleanup.conf",
            "shellprocess-targetcleanup.conf",
            "grubcfg.conf",
            "bootloader.conf",
            "finished.conf",
        ):
            path = MODULES / name
            self.assertTrue(path.is_file(), name)
            if load_yaml(path) is None and _yaml_available():
                self.fail(f"{name} does not parse as YAML")

    def test_unpackfs_source_is_live_medium_squashfs(self):
        text = (MODULES / "unpackfs.conf").read_text(encoding="utf-8")
        self.assertIn("/run/live/medium/live/filesystem.squashfs", text)
        self.assertIn('sourcefs: "squashfs"', text)

    def test_users_uses_debian_groups_and_sudo(self):
        text = (MODULES / "users.conf").read_text(encoding="utf-8")
        self.assertIn("sudoersGroup: sudo", text)
        self.assertIn("- sudo", text)
        # "wheel" is mentioned in a comment explaining its absence; the
        # group list itself must not contain it.
        groups = [
            line.strip()[2:].strip()
            for line in text.splitlines()
            if line.strip().startswith("- ")
        ]
        self.assertNotIn("wheel", groups)
        self.assertIn("setRootPassword: false", text)
        self.assertIn("doAutologin: false", text)

    def test_removeuser_targets_live_user(self):
        text = (MODULES / "removeuser.conf").read_text(encoding="utf-8")
        self.assertRegex(text, r"(?m)^username:\s*user\s*$")

    def test_displaymanager_is_sddm_plasma(self):
        text = (MODULES / "displaymanager.conf").read_text(encoding="utf-8")
        self.assertIn("- sddm", text)
        # Plasma X11 is the installed default since 2026-12-13
        # (Wayland session looped in VirtualBox); Wayland selectable.
        self.assertIn("startplasma-x11", text)
        self.assertIn('desktopFile: "plasmax11"', text)

    def test_bootloader_is_grub_efi(self):
        text = (MODULES / "bootloader.conf").read_text(encoding="utf-8")
        for needle in (
            'efiBootLoader: "grub"',
            'efiBootloaderId: "all-for-one"',
            'grubInstall: "grub-install"',
            'grubMkconfig: "grub-mkconfig"',
            'grubCfg: "/boot/grub/grub.cfg"',
        ):
            self.assertIn(needle, text)

    def test_services_enable_afo_units(self):
        text = (MODULES / "services-systemd.conf").read_text(encoding="utf-8")
        for unit in (
            "sddm.service",
            "NetworkManager.service",
            "afo-firewall.service",
            "clamav-daemon.service",
            "afo-shield-onaccess.service",
            "afo-shield-freshclam.timer",
            "afo-shield-signatures.timer",
        ):
            self.assertIn(unit, text)

    def test_packages_remove_live_and_installer(self):
        live = (MODULES / "packages-livecleanup.conf").read_text(encoding="utf-8")
        for package in ("live-boot", "live-config", "live-config-systemd", "live-tools"):
            self.assertIn(package, live)
        self.assertIn("backend: apt", live)
        self.assertIn("update_db: false", live)
        installer = (MODULES / "packages-installercleanup.conf").read_text(
            encoding="utf-8"
        )
        self.assertRegex(installer, r"(?m)^\s*-\s*calamares\s*$")

    def test_targetcleanup_strips_live_autologin(self):
        text = (MODULES / "shellprocess-targetcleanup.conf").read_text(
            encoding="utf-8"
        )
        self.assertIn("/etc/sddm.conf.d/10-afo.conf", text)
        self.assertIn("User=user", text)
        self.assertIn("/etc/sudoers.d/live", text)

    def test_partition_esp_and_gpt_defaults(self):
        # VMware 2026-12-14: installer errored creating the boot
        # partition, forced manual partitioning, then finished
        # without installing a bootloader to the virtual disk.
        # Pin the automated layout Calamares must offer: GPT, a
        # 512MiB ESP mounted /boot/efi, ext4 root default.
        data = load_yaml(MODULES / "partition.conf")
        if data is None:
            self.skipTest("PyYAML not available")
        self.assertEqual(data["defaultPartitionTableType"], "gpt")
        self.assertEqual(data["defaultFileSystemType"], "ext4")
        self.assertEqual(data["efi"]["mountPoint"], "/boot/efi")
        self.assertEqual(data["efi"]["recommendedSize"], "512MiB")
        self.assertEqual(data["efi"]["minimumSize"], "256MiB")

    def test_no_hardcoded_disk_device_in_installer_config(self):
        # SATA/SCSI (sda), NVMe (nvme0n1) and virtio (vda) target
        # disks must all work; the install device comes from
        # Calamares partition data, never a hardcoded node.
        for name in ("partition.conf", "mount.conf", "bootloader.conf",
                     "unpackfs.conf", "fstab.conf"):
            lines = (MODULES / name).read_text(encoding="utf-8").splitlines()
            text = "\n".join(ln for ln in lines
                              if not ln.strip().startswith("#"))
            self.assertNotRegex(text, r"/dev/(sda|nvme\d|vda)", name)

    def test_amd64_image_has_bios_and_efi_grub(self):
        # The hybrid ISO boots under legacy BIOS (VirtualBox/VMware
        # defaults), so an install started in BIOS mode needs
        # grub-pc-bin for grub-install --target=i386-pc; UEFI mode
        # needs grub-efi + shim. Missing grub-pc-bin shipped a
        # BIOS-mode install with no bootloader on disk (2026-12-14).
        text = (ROOT / "build/amd64/packages/architecture.list.chroot").read_text(
            encoding="utf-8")
        pkgs = [ln.strip() for ln in text.splitlines()
                if ln.strip() and not ln.strip().startswith("#")]
        for pkg in ("grub-pc-bin", "grub-efi-amd64-bin",
                    "grub-efi-amd64-signed", "shim-signed",
                    "isolinux", "syslinux-common"):
            self.assertIn(pkg, pkgs)


def _yaml_available():
    try:
        import yaml  # noqa: F401
    except ImportError:
        return False
    return True


if __name__ == "__main__":
    unittest.main()
