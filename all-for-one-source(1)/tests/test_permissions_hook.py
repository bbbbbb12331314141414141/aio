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
    "usr/share/plasma/look-and-feel/org.allforone.desktop",
)
PARENTS = (
    "usr/share/wallpapers",
    "usr/share/plasma",
    "usr/share/plasma/look-and-feel",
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


if __name__ == "__main__":
    unittest.main()
