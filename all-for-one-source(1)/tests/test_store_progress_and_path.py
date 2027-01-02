"""Tests for the AFO Store progress/installed-state fix and the
/usr/local/bin/afo-* PATH commands (Adrian's 2027-01-01 live test:
Spotify did install, but the store showed no progress and no
installed update; and "add afo-store command").

Behavioural coverage lives in the Qt harnesses:
  desktop/afo-store/tests/test_backend.cpp (async task, progress
    parsing, exact Spotify command, failure message, flood output)
  desktop/afo-store/tst_store.qml (installing -> installed and
    installing -> error state transitions, progress bar/label,
    disabled button)
This file pins the wiring those harnesses cannot see: the PATH
wrappers in the image includes, the permissions hook asserting
their exec bits, the branding-updater allowlist covering them,
the owned-files inventory discovering them, and the shipped
Main.qml mirror matching the desktop source.
"""

import importlib.machinery
import importlib.util
import json
import os
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
INCLUDES = ROOT / "build/common/includes.chroot"
LOCAL_BIN = INCLUDES / "usr/local/bin"
HOOK = ROOT / "build/common/hooks/live/0230-afo-permissions.hook.chroot"

# app -> the installed path its PATH wrapper must exec.
WRAPPERS = {
    "afo-store": "/usr/lib/afo/afo-store",
    "afo-settings": "/usr/lib/afo/afo-settings",
    "afo-files": "/usr/lib/afo/afo-files",
    "afo-welcome": "/usr/lib/afo/afo-welcome",
    # afo-security's real launcher (QML import setup) is /usr/bin;
    # the /usr/local/bin wrapper delegates to it.
    "afo-security": "/usr/bin/afo-security",
}


class TestPathWrappers(unittest.TestCase):
    def test_wrappers_exist_executable_and_exec_the_app(self):
        for app, target in WRAPPERS.items():
            wrapper = LOCAL_BIN / app
            self.assertTrue(wrapper.is_file(), f"{app} wrapper missing")
            mode = stat.S_IMODE(wrapper.stat().st_mode)
            self.assertTrue(mode & 0o111,
                            f"{app} wrapper not executable: {oct(mode)}")
            text = wrapper.read_text(encoding="utf-8")
            self.assertTrue(text.startswith("#!/bin/sh"), app)
            self.assertIn(f'exec {target} "$@"', text, app)
            subprocess.run(["sh", "-n", str(wrapper)], check=True)

    def test_hook_asserts_wrapper_exec_bits(self):
        hook = HOOK.read_text(encoding="utf-8")
        for app in WRAPPERS:
            self.assertIn(f"require_exec /usr/local/bin/{app}", hook, app)

    def test_branding_updater_allowlist_covers_wrappers(self):
        # usr/local/bin/afo- is an allow prefix, so the auto-apply
        # updater can deliver/fix these wrappers on installed
        # systems without a new image.
        for rel in ("system/afo-update/afo-branding-update",
                    "build/common/includes.chroot/usr/local/bin/"
                    "afo-branding-update"):
            text = (ROOT / rel).read_text(encoding="utf-8")
            self.assertIn('"usr/local/bin/afo-"', text, rel)

    def test_owned_files_discovers_local_bin_wrappers(self):
        loader = importlib.machinery.SourceFileLoader(
            "afo_owned_files",
            str(ROOT / "system/afo-update/afo-owned-files"))
        spec = importlib.util.spec_from_loader(loader.name, loader)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        with tempfile.TemporaryDirectory() as tmp:
            bindir = Path(tmp) / "usr/local/bin"
            bindir.mkdir(parents=True)
            for app in WRAPPERS:
                (bindir / app).write_text("#!/bin/sh\n", encoding="utf-8")
            found = module.discover(tmp)
        for app in WRAPPERS:
            self.assertIn(f"/usr/local/bin/{app}", found, app)
        # Both copies of the tool carry the discovery dir.
        for rel in ("system/afo-update/afo-owned-files",
                    "build/common/includes.chroot/usr/local/bin/"
                    "afo-owned-files"):
            self.assertIn('"usr/local/bin"',
                          (ROOT / rel).read_text(encoding="utf-8"), rel)


class TestStoreProgressWiring(unittest.TestCase):
    def test_shipped_main_qml_mirrors_desktop_source(self):
        source = (ROOT / "desktop/afo-store/Main.qml").read_bytes()
        shipped = (INCLUDES / "usr/share/afo/afo-store/Main.qml").read_bytes()
        self.assertEqual(source, shipped)

    def test_main_qml_progress_and_busy_state(self):
        qml = (ROOT / "desktop/afo-store/Main.qml").read_text(
            encoding="utf-8")
        for needle in ('objectName: "installProgress"',
                       'objectName: "progressLabel"',
                       "enabled: !root.busy",
                       "root.backend.startAction",
                       "onTaskProgress",
                       "onTaskFinished",
                       "flatpak install --system -y --noninteractive "
                       "flathub "):
            self.assertIn(needle, qml, needle)

    def test_backend_async_progress_and_spotify_command(self):
        cpp = (ROOT / "desktop/afo-store/src/StoreBackend.cpp").read_text(
            encoding="utf-8")
        header = (ROOT / "desktop/afo-store/src/StoreBackend.h").read_text(
            encoding="utf-8")
        self.assertIn("taskProgress", header)
        self.assertIn("startAction", header)
        self.assertIn(
            '"flatpak install --system -y --noninteractive flathub "',
            cpp)
        self.assertIn('QStringLiteral("--noninteractive")', cpp)
        self.assertIn('QStringLiteral("remote-list")', cpp)

    def test_spotify_catalogue_entry(self):
        data = json.loads(
            (ROOT / "desktop/afo-store/apps.json").read_text(
                encoding="utf-8"))
        spotify = [a for a in data["apps"] if a["name"] == "Spotify"]
        self.assertEqual(len(spotify), 1)
        self.assertEqual(spotify[0]["source"], "Flatpak")
        self.assertEqual(spotify[0]["flatpakId"], "com.spotify.Client")


if __name__ == "__main__":
    unittest.main()
