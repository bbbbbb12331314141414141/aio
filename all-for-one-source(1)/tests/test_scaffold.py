import importlib.util
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def load_afo_info():
    path = ROOT / "system/afo-info/afo-info.py"
    spec = importlib.util.spec_from_file_location("afo_info", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class ScaffoldTests(unittest.TestCase):
    def test_validation_script(self):
        result = subprocess.run(
            [sys.executable, str(ROOT / "scripts/validate.py")],
            text=True,
            capture_output=True,
            check=False,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("validation passed", result.stdout)

    def test_both_architecture_configs_exist(self):
        for arch in ("amd64", "arm64"):
            config = ROOT / f"build/{arch}/live-build/auto/config"
            text = config.read_text(encoding="utf-8")
            self.assertIn(f"--architecture {arch}", text)
            self.assertIn("--distribution trixie", text)

    def test_grub_live_config_has_auto_boot_timeout(self):
        # The stock live-build GRUB template sets default=0 but no timeout,
        # so the AMD64 QEMU boot test waited indefinitely for Enter. The
        # AFO override must set a finite timeout, and prepare-live-build.sh
        # must copy it into both architecture trees.
        config = ROOT / "build/common/bootloaders/grub-pc/config.cfg"
        text = config.read_text(encoding="utf-8")
        self.assertIn("set default=0", text)
        self.assertIn("set timeout=10", text)
        prepare = (ROOT / "scripts/prepare-live-build.sh").read_text(
            encoding="utf-8"
        )
        self.assertIn("build/common/bootloaders/grub-pc", prepare)
        self.assertIn("config/bootloaders/grub-pc", prepare)

    def test_amd64_iso_boots_bios_and_uefi(self):
        # Regression (2026-12-13): the amd64 ISO was UEFI-only
        # (--bootloaders grub-efi), so VirtualBox in its default BIOS
        # mode reported "no bootable media found". The amd64 image must
        # carry BOTH syslinux/isolinux (BIOS) and grub-efi (UEFI), the
        # isolinux menu must auto-boot (stock timeout 0 waits forever),
        # and prepare-live-build.sh must stage the isolinux override.
        amd64 = (
            ROOT / "build/amd64/live-build/auto/config"
        ).read_text(encoding="utf-8")
        self.assertIn('--bootloaders "syslinux,grub-efi"', amd64)
        packages = (
            ROOT / "build/amd64/packages/architecture.list.chroot"
        ).read_text(encoding="utf-8")
        self.assertIn("\nisolinux\n", packages)
        self.assertIn("\nsyslinux-common\n", packages)
        isolinux = (
            ROOT / "build/common/bootloaders/isolinux/isolinux.cfg"
        ).read_text(encoding="utf-8")
        self.assertIn("timeout 100", isolinux)
        self.assertNotIn("\ntimeout 0", isolinux)
        prepare = (ROOT / "scripts/prepare-live-build.sh").read_text(
            encoding="utf-8"
        )
        self.assertIn("build/common/bootloaders/isolinux", prepare)
        self.assertIn("config/bootloaders/isolinux", prepare)
        # ARM64 has no BIOS/isolinux; it stays UEFI-only by design.
        arm64 = (
            ROOT / "build/arm64/live-build/auto/config"
        ).read_text(encoding="utf-8")
        self.assertIn("--bootloaders grub-efi", arm64)
        self.assertNotIn("syslinux", arm64)

    def test_debian_maintains_packages_policy(self):
        spec = (ROOT / "docs/architecture/TECHNICAL_SPECIFICATION.md").read_text(
            encoding="utf-8"
        )
        self.assertIn("Debian maintains", spec)
        self.assertIn("does not fork, patch", spec)
        self.assertIn("trixie-security", spec)

    def test_afo_info_parser(self):
        module = load_afo_info()
        values = module.parse_os_release('NAME="All For One"\nID=afo\n# comment\n')
        self.assertEqual(values["NAME"], "All For One")
        self.assertEqual(values["ID"], "afo")

    def test_steam_is_amd64_only_with_i386_graphics(self):
        steam = (ROOT / "build/amd64/packages/steam.list.chroot").read_text(
            encoding="utf-8"
        )
        for package in [
            "steam-installer",
            "steam-devices",
            "mesa-vulkan-drivers",
            "libglx-mesa0:i386",
            "mesa-vulkan-drivers:i386",
            "libgl1-mesa-dri:i386",
        ]:
            self.assertIn(package, steam)
        arm_manifests = "\n".join(
            path.read_text(encoding="utf-8")
            for path in (ROOT / "build/arm64/packages").glob("*.list.chroot")
        )
        self.assertNotIn("steam-installer", arm_manifests)
        amd_sources = (
            ROOT / "build/amd64/includes.chroot/etc/apt/sources.list.d/debian.sources"
        ).read_text(encoding="utf-8")
        self.assertIn("Architectures: amd64 i386", amd_sources)
        self.assertIn("contrib", amd_sources)

    def test_no_unbuilt_afo_packages_in_manifests(self):
        for manifest in (ROOT / "build").glob("**/*.list.chroot"):
            for line in manifest.read_text(encoding="utf-8").splitlines():
                package = line.strip()
                if package and not package.startswith("#"):
                    self.assertFalse(package.startswith("afo-"), manifest)


class BrandAndAppsTests(unittest.TestCase):
    """AFO brand system, apps, and environment remaster.

    These check the AFO-original files only. They do not touch the
    live-build trees or require a running image.
    """

    FORBIDDEN = (
        "Plus Ultra",
        "Deku",
        "Midoriya",
        "Bakugo",
        "U.A.",
        "UA High",
        "All Might",
        "One For All",
    )
    # File types scanned for forbidden strings. Markdown docs are excluded:
    # they may discuss the original-art-only rule in prose.
    SCANNED_SUFFIXES = {
        ".qml",
        ".svg",
        ".json",
        ".py",
        ".cpp",
        ".h",
        ".txt",
        ".desktop",
        ".conf",
        ".script",
        ".plymouth",
        ".js",
        ".sh",
    }

    def test_brand_files_exist(self):
        brand = ROOT / "desktop/afo-brand"
        for rel in (
            "tokens.json",
            "AFOTheme.qml",
            "qmldir",
            "components/AFOButton.qml",
            "components/AFOCard.qml",
            "components/AFOHeader.qml",
            "components/AFOSearchField.qml",
            "components/AFOChip.qml",
            "components/AFOSidebarItem.qml",
            "components/AFOSectionTitle.qml",
            "assets/afo-emblem.svg",
            "assets/afo-wordmark.svg",
            "assets/afo-logo.svg",
        ):
            self.assertTrue((brand / rel).is_file(), rel)

    def test_tokens_match_theme(self):
        import json

        tokens = json.loads(
            (ROOT / "desktop/afo-brand/tokens.json").read_text(encoding="utf-8")
        )
        theme = (ROOT / "desktop/afo-brand/AFOTheme.qml").read_text(
            encoding="utf-8"
        )
        def flatten(mapping, prefix=""):
            for key, value in mapping.items():
                if isinstance(value, dict):
                    yield from flatten(value, f"{prefix}{key}.")
                else:
                    yield f"{prefix}{key}", value

        colors = list(flatten(tokens["colors"]))
        self.assertGreaterEqual(len(colors), 10)
        for name, value in colors:
            if isinstance(value, str) and value.startswith("#"):
                self.assertIn(
                    value.lower(), theme.lower(), f"color {name} {value}"
                )

    def test_app_entry_points_exist(self):
        for app, main in (
            ("afo-welcome", "Main.qml"),
            ("afo-store", "Main.qml"),
            ("afo-files", "Main.qml"),
            ("afo-settings", "Main.qml"),
        ):
            app_dir = ROOT / f"desktop/{app}"
            self.assertTrue((app_dir / main).is_file(), f"{app}/{main}")
            self.assertTrue(
                (app_dir / f"{app}.desktop").is_file(), f"{app}.desktop"
            )
            self.assertTrue((app_dir / "README.md").is_file(), f"{app} README")

    def test_store_catalogue_is_real(self):
        import json

        catalogue = json.loads(
            (ROOT / "desktop/afo-store/apps.json").read_text(encoding="utf-8")
        )
        apps = catalogue["apps"] if isinstance(catalogue, dict) else catalogue
        self.assertGreaterEqual(len(apps), 18)
        for app in apps:
            self.assertIn("name", app)
            self.assertIn("package", app)
            self.assertIn("category", app)
            self.assertIn(app.get("source"), ("Debian", "Flatpak", "Snap"))
            if app.get("source") == "Snap":
                # Snap names are lowercase letters, digits and hyphens.
                import re

                self.assertRegex(app["package"], r"^[a-z0-9][a-z0-9-]*$")
                self.assertEqual(app.get("component"), "stable")

    def test_environment_files_exist(self):
        for rel in (
            "desktop/afo-brand/wallpapers/afo-hero-dark.png",
            "desktop/afo-brand/wallpapers/afo-hero-dark.svg",
            "desktop/afo-brand/wallpapers/afo-hero-light.png",
            "desktop/afo-brand/wallpapers/afo-subtle.png",
            "desktop/afo-sddm/afo/Main.qml",
            "desktop/afo-sddm/afo/theme.conf",
            "desktop/afo-boot/grub/theme.txt",
            "desktop/afo-boot/plymouth/afo.script",
            "docs/desktop/AFO_BRAND.md",
            "docs/desktop/AFO_ENVIRONMENT.md",
            "docs/desktop/AFO_BRAND_AND_APPS.md",
            "docs/development/AFO_BRAND_UPDATES.md",
        ):
            self.assertTrue((ROOT / rel).is_file(), rel)

    def test_svg_assets_are_valid_xml(self):
        import xml.etree.ElementTree as ET

        svgs = list((ROOT / "desktop").rglob("*.svg"))
        self.assertGreater(len(svgs), 10)
        for svg in svgs:
            try:
                ET.parse(svg)
            except ET.ParseError as exc:
                self.fail(f"{svg.relative_to(ROOT)}: {exc}")

    def test_no_forbidden_strings_in_app_sources(self):
        hits = []
        for path in (ROOT / "desktop").rglob("*"):
            if not path.is_file() or path.suffix not in self.SCANNED_SUFFIXES:
                continue
            text = path.read_text(encoding="utf-8", errors="replace")
            for forbidden in self.FORBIDDEN:
                if forbidden in text:
                    hits.append(f"{path.relative_to(ROOT)}: {forbidden}")
        self.assertEqual(hits, [])

    def test_qml_files_parse(self):
        qmllint = Path("/usr/lib/qt6/bin/qmllint")
        if not qmllint.is_file():
            self.skipTest("qmllint not installed on this host")
        qml_files = [
            path
            for path in (ROOT / "desktop").rglob("*.qml")
            if "test" not in path.name.lower()
            and ".build" not in path.parts
        ]
        self.assertGreater(len(qml_files), 10)
        failures = []
        for qml in qml_files:
            result = subprocess.run(
                [str(qmllint), "-I", str(ROOT / "desktop/afo-brand"),
                 str(qml)],
                text=True,
                capture_output=True,
                check=False,
            )
            # qmllint 6.4.2 reports type-database gaps as warnings on
            # stderr and exits non-zero for some files; only real parse
            # errors (reported as "error:") fail this test.
            if "error:" in (result.stdout + result.stderr).lower():
                failures.append(
                    f"{qml.relative_to(ROOT)}: {result.stdout}{result.stderr}"
                )
        self.assertEqual(failures, [])


if __name__ == "__main__":
    unittest.main()
