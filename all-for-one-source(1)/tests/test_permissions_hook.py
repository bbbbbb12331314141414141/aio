"""Tests for the 0230-afo-permissions hook's wallpaper/LnF coverage.

Regression coverage for the ISO 404663f8 live boot: Plymouth, Welcome,
firewall, apt and Shield were all fixed, but the desktop wallpaper was
still stock KDE purple. In the guest, /usr/share/wallpapers/AFOHeroDark,
AFOHeroLight, AFOSubtle and /usr/share/plasma/look-and-feel/
org.allforone.desktop were drwxrwx--- (0770) with files -rw-rw----
(0660), so the live user got Permission denied and Plasma fell back to
stock. Those trees were added after the 0230 hook was written, so the
hook did not cover them (its old lowercase afo-* wallpaper glob never
matched the AFOHero* names), and their source-tree modes were
restrictive.

These tests pin both halves of the fix: the source-tree modes are
0755/0644, and the hook — exercised against a fake root via
AFO_PERMISSIONS_ROOT, with the four trees scrambled back to 0770/0660 —
normalizes them to 0755/0644, leaves Debian's neighbouring packages
untouched, and fails loudly (exit 1) when any one of the four trees is
missing.

Same regression, installer edition (ISO 68309a83 live boot): the
desktop, wallpaper and Welcome Center all passed, but /etc/calamares
shipped drwxrwx--- (0770) root:root — installer/calamares source modes
were 2770/0660 and prepare-live-build.sh copies settings.conf and
branding/afo into includes.chroot/etc/calamares/ — so the live user
could not read settings.conf and Calamares refused to start
("Cowardly refusing to continue startup without settings"). The hook
had only optional Calamares entries and never normalized the
/etc/calamares parent. The installer is core, not optional, so these
tests also pin: installer/calamares source modes 0755/0644, the hook
normalizing a scrambled 0770/0660 /etc/calamares tree (parents,
branding tree, settings.conf) to 0755/0644, and exit 1 when any
required Calamares path is removed.
"""

import os
import shutil
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
INCLUDES = ROOT / "build/common/includes.chroot"
HOOK = ROOT / "build/common/hooks/live/0230-afo-permissions.hook.chroot"
INSTALLER = ROOT / "installer/calamares"

# The Calamares config as it lands in the image. prepare-live-build.sh
# copies installer/calamares/settings.conf and branding/afo into
# includes.chroot/etc/calamares/, so these paths are NOT in
# build/common/includes.chroot — the fake root stubs them (below),
# exactly like the afo-info stub. Every one is required coverage in
# the hook: traversal on the two parents, recursive on branding/afo,
# readable settings.conf.
CALAMARES_TREE = "etc/calamares"
CALAMARES_REQUIRED = (
    "etc/calamares",
    "etc/calamares/branding",
    "etc/calamares/branding/afo",
    "etc/calamares/settings.conf",
)

# The four AFO packages inside Debian-owned trees, relative to the
# image root. Named explicitly in the hook; never a recursive chmod of
# the Debian parent directories.
PACKAGES = (
    "usr/share/wallpapers/AFOHeroDark",
    "usr/share/wallpapers/AFOHeroLight",
    "usr/share/wallpapers/AFOSubtle",
    "usr/share/wallpapers/AFOJapanFujiPagoda",
    "usr/share/wallpapers/AFOJapanFushimiInari",
    "usr/share/wallpapers/AFOJapanArashiyamaBamboo",
    "usr/share/wallpapers/AFOKoreaGwanghwamun",
    "usr/share/wallpapers/AFOChinaGreatWall",
    "usr/share/wallpapers/AFOCambodiaAngkorWat",
    "usr/share/wallpapers/AFOIndiaTajMahal",
    "usr/share/wallpapers/AFOTurkiyeHagiaSophia",
    "usr/share/wallpapers/AFOCzechiaPragueSunrise",
    "usr/share/wallpapers/AFOSloveniaLakeBohinj",
    "usr/share/wallpapers/AFONorwayLofotenAurora",
    "usr/share/wallpapers/AFOSouthAfricaSavanna",
    "usr/share/wallpapers/AFOSaharaDunes",
    "usr/share/wallpapers/AFOPeruMachuPicchu",
    "usr/share/wallpapers/AFONavajoMonumentValley",
    "usr/share/wallpapers/AFONewZealandMilfordSound",
    "usr/share/wallpapers/AFOSouthAfricaCapeOfGoodHope",
    "usr/share/wallpapers/AFOAbstractColorSigns",
    "usr/share/plasma/look-and-feel/org.allforone.desktop",
    "usr/share/plasma/look-and-feel/org.allforone.light",
    "usr/share/plasma/desktoptheme/AFODark",
    "usr/share/plasma/desktoptheme/AFOLight",
)
PARENTS = (
    "usr/share/wallpapers",
    "usr/share/plasma",
    "usr/share/plasma/look-and-feel",
    "usr/share/plasma/desktoptheme",
    "usr/share/color-schemes",
)
# Debian-owned neighbours the hook must not touch.
DEBIAN_NEIGHBOURS = (
    "usr/share/wallpapers/Next",
    "usr/share/plasma/look-and-feel/org.kde.breezedark.desktop",
)


def mode(path):
    return stat.S_IMODE(path.stat().st_mode)


def scramble(tree):
    """Reset a tree to the broken 0770 dirs / 0660 files modes."""
    for dirpath, _dirnames, filenames in os.walk(tree):
        os.chmod(dirpath, 0o770)
        for name in filenames:
            os.chmod(Path(dirpath) / name, 0o660)


def assert_tree_modes(test, tree, dir_mode, file_mode):
    for dirpath, _dirnames, filenames in os.walk(tree):
        test.assertEqual(
            mode(Path(dirpath)), dir_mode, f"{dirpath}: dir mode"
        )
        for name in filenames:
            path = Path(dirpath) / name
            test.assertEqual(mode(path), file_mode, f"{path}: file mode")


class SourceModeTests(unittest.TestCase):
    def test_source_tree_modes_are_world_readable(self):
        for rel in PACKAGES:
            assert_tree_modes(self, INCLUDES / rel, 0o755, 0o644)
        for rel in PARENTS:
            self.assertEqual(mode(INCLUDES / rel), 0o755, rel)

    def test_installer_source_modes_are_world_readable(self):
        # installer/calamares is copied into /etc/calamares by
        # prepare-live-build.sh; restrictive source modes there are
        # what shipped /etc/calamares as 0770 on ISO 68309a83.
        assert_tree_modes(self, INSTALLER, 0o755, 0o644)


class PermissionsHookFakeRootTests(unittest.TestCase):
    def make_fake_root(self, tmp):
        fake = Path(tmp) / "root"
        shutil.copytree(INCLUDES, fake, symlinks=True)
        # prepare-live-build.sh installs afo-info from outside
        # includes.chroot; the hook requires it, so stub it here.
        afo_info = fake / "usr/local/bin/afo-info"
        afo_info.write_text("#!/bin/sh\n", encoding="utf-8")
        afo_info.chmod(0o660)
        # prepare-live-build.sh likewise installs the Calamares config
        # from installer/calamares/, outside includes.chroot; the hook
        # requires it, so stub the same layout here. Contents are
        # irrelevant to the hook (modes only) — branding.desc and the
        # module configs are owned elsewhere.
        branding = fake / CALAMARES_TREE / "branding/afo"
        branding.mkdir(parents=True)
        (fake / CALAMARES_TREE / "settings.conf").write_text(
            "# stub\n", encoding="utf-8"
        )
        (branding / "branding.desc").write_text("# stub\n", encoding="utf-8")
        # Debian-owned neighbours, scrambled: the hook must leave
        # these exactly as they are (no recursion into Debian trees).
        for rel in DEBIAN_NEIGHBOURS:
            neighbour = fake / rel / "contents"
            neighbour.mkdir(parents=True)
            (neighbour / "metadata.json").write_text("{}\n", encoding="utf-8")
            scramble(fake / rel)
        return fake

    def run_hook(self, fake):
        env = dict(os.environ, AFO_PERMISSIONS_ROOT=str(fake))
        return subprocess.run(
            ["sh", str(HOOK)],
            env=env,
            capture_output=True,
            text=True,
            timeout=60,
        )

    def test_hook_normalizes_scrambled_packages(self):
        with tempfile.TemporaryDirectory() as tmp:
            fake = self.make_fake_root(tmp)
            for rel in PACKAGES:
                scramble(fake / rel)
            for rel in PARENTS:
                os.chmod(fake / rel, 0o770)

            result = self.run_hook(fake)

            self.assertEqual(
                result.returncode, 0, f"hook failed: {result.stderr}"
            )
            for rel in PACKAGES:
                assert_tree_modes(self, fake / rel, 0o755, 0o644)
            for rel in PARENTS:
                self.assertEqual(mode(fake / rel), 0o755, rel)
            # Debian's packages were not chmodded.
            for rel in DEBIAN_NEIGHBOURS:
                assert_tree_modes(self, fake / rel, 0o770, 0o660)

    def test_hook_fails_loudly_when_a_package_is_missing(self):
        for rel in PACKAGES:
            with self.subTest(missing=rel), tempfile.TemporaryDirectory() as tmp:
                fake = self.make_fake_root(tmp)
                shutil.rmtree(fake / rel)

                result = self.run_hook(fake)

                self.assertEqual(
                    result.returncode,
                    1,
                    f"hook must fail without {rel}: {result.stdout}",
                )
                self.assertIn("/" + rel, result.stderr)

    def test_hook_normalizes_scrambled_calamares(self):
        with tempfile.TemporaryDirectory() as tmp:
            fake = self.make_fake_root(tmp)
            # The ISO 68309a83 state: whole tree 0770 dirs / 0660 files.
            scramble(fake / CALAMARES_TREE)

            result = self.run_hook(fake)

            self.assertEqual(
                result.returncode, 0, f"hook failed: {result.stderr}"
            )
            assert_tree_modes(self, fake / CALAMARES_TREE, 0o755, 0o644)

    def test_hook_fails_loudly_when_calamares_path_is_missing(self):
        for rel in CALAMARES_REQUIRED:
            with self.subTest(missing=rel), tempfile.TemporaryDirectory() as tmp:
                fake = self.make_fake_root(tmp)
                target = fake / rel
                if target.is_dir():
                    shutil.rmtree(target)
                else:
                    target.unlink()

                result = self.run_hook(fake)

                self.assertEqual(
                    result.returncode,
                    1,
                    f"hook must fail without {rel}: {result.stdout}",
                )
                self.assertIn("/" + rel, result.stderr)



class TopLevelModeTests(unittest.TestCase):
    """2026-12-24: shipped "/" 2770 killed dbus (200/CHDIR)."""

    def test_hook_normalizes_top_level(self):
        with tempfile.TemporaryDirectory() as tmp:
            fake = PermissionsHookFakeRootTests().make_fake_root(tmp)
            for rel in ("opt", "tmp", "root", "var/lib/sddm",
                        "etc/X11/xorg.conf.d"):
                (fake / rel).mkdir(parents=True, exist_ok=True)
            (fake / "etc/X11/xorg.conf.d/99-test.conf").write_text("#\n")
            os.chmod(fake, 0o2770)
            os.chmod(fake / "opt", 0o2770)
            os.chmod(fake / "tmp", 0o3777)
            os.chmod(fake / "root", 0o2700)
            os.chmod(fake / "etc/X11", 0o770)
            os.chmod(fake / "etc/X11/xorg.conf.d/99-test.conf", 0o660)
            result = PermissionsHookFakeRootTests().run_hook(fake)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(mode(fake), 0o755)
            self.assertEqual(mode(fake / "opt"), 0o755)
            self.assertEqual(mode(fake / "tmp"), 0o1777)
            self.assertEqual(mode(fake / "root"), 0o700)
            self.assertEqual(mode(fake / "var/lib/sddm"), 0o750)
            self.assertEqual(
                mode(fake / "etc/X11/xorg.conf.d/99-test.conf"), 0o644)

    def test_source_etc_afo_files_world_readable(self):
        allow = {"shadow", "gshadow", "sudoers"}
        for path in (INCLUDES / "etc").rglob("*"):
            if path.is_file() and not path.is_symlink():
                if path.name in allow:
                    continue
                self.assertTrue(mode(path) & 0o004,
                                f"{path} not world-readable")
            if path.is_dir():
                self.assertEqual(mode(path), 0o755, str(path))


    def test_apt_sources_dedup_and_lists_modes(self):
        with tempfile.TemporaryDirectory() as tmp:
            fake = PermissionsHookFakeRootTests().make_fake_root(tmp)
            src_d = fake / "etc/apt/sources.list.d"
            src_d.mkdir(parents=True, exist_ok=True)
            (src_d / "debian.sources").write_text(
                "Types: deb\nSuites: trixie trixie-updates\n")
            (fake / "etc/apt/sources.list").write_text(
                "deb http://deb.debian.org/debian/ trixie main\n")
            lists = fake / "var/lib/apt/lists"
            (lists / "partial").mkdir(parents=True)
            os.chmod(fake / "var/lib/apt", 0o2755)
            os.chmod(lists, 0o2770)
            result = PermissionsHookFakeRootTests().run_hook(fake)
            self.assertEqual(result.returncode, 0, result.stderr)
            sources = (fake / "etc/apt/sources.list").read_text()
            self.assertNotIn("deb http", sources)
            self.assertIn("debian.sources", sources)
            self.assertEqual(mode(lists), 0o755)
            self.assertEqual(mode(fake / "var/lib/apt"), 0o755)
            self.assertEqual(mode(lists / "partial"), 0o700)
            # GitHub must never be an APT source.
            for f in (fake / "etc/apt").rglob("*"):
                if f.is_file():
                    self.assertNotIn("github", f.read_text().lower())

    def test_target_verify_repairs_top_level(self):
        verify = (INCLUDES / "usr/libexec/afo-target-verify").read_text()
        self.assertIn('chmod 0755 "${ROOT:-/}"', verify)
        self.assertIn('chmod 1777 "$ROOT/tmp"', verify)
        self.assertIn("chown sddm:sddm /var/lib/sddm", verify)

if __name__ == "__main__":
    unittest.main()
