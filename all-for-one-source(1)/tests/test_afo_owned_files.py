"""Tests for system/afo-update/afo-owned-files inventory generator."""
import importlib.util
import tempfile
import unittest
from datetime import datetime, timezone
from importlib.machinery import SourceFileLoader
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WHEN = datetime(2026, 12, 12, 12, 0, tzinfo=timezone.utc)


def load():
    loader = SourceFileLoader(
        "afo_owned_files", str(ROOT / "system/afo-update/afo-owned-files"))
    spec = importlib.util.spec_from_loader("afo_owned_files", loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


owned = load()


def fake_root(tmp):
    root = Path(tmp)
    for rel in ("etc/afo-release", "etc/sddm.conf.d/10-afo.conf",
                "etc/apt/sources.list", "etc/xdg/kdeglobals",
                "usr/share/sddm/themes/afo/theme.conf",
                "usr/share/wallpapers/afo/wall.png",
                "usr/share/afo-welcome/app.py",
                "usr/bin/afo-info", "usr/bin/firefox",
                "usr/share/firefox/browser", "var/lib/afo/state"):
        path = root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("x")
    return root


class OwnedFilesTests(unittest.TestCase):
    def test_discovers_existing_afo_paths_only(self):
        with tempfile.TemporaryDirectory() as tmp:
            paths = owned.discover(fake_root(tmp))
            for expected in ("/etc/afo-release",
                             "/etc/sddm.conf.d/10-afo.conf",
                             "/usr/share/sddm/themes/afo/",
                             "/usr/share/wallpapers/afo/",
                             "/usr/share/afo-welcome/",
                             "/usr/bin/afo-info",
                             "/var/lib/afo/",
                             "/etc/apt/sources.list"):
                self.assertIn(expected, paths)
            # Debian-owned files are never claimed.
            self.assertNotIn("/usr/bin/firefox", paths)
            self.assertFalse(any("firefox" in p for p in paths))
            # Missing candidates are not claimed.
            self.assertNotIn("/usr/share/plymouth/themes/afo/", paths)
            self.assertEqual(paths, sorted(paths))

    def test_render_and_missing_comments(self):
        with tempfile.TemporaryDirectory() as tmp:
            result = owned.generate(fake_root(tmp), include_missing=True,
                                    when=WHEN)
            self.assertIn("# All For One owned-files inventory",
                          result["content"])
            self.assertIn("/etc/afo-release\n", result["content"])
            self.assertIn("# missing at generation time: "
                          "/usr/share/plymouth/themes/afo/",
                          result["content"])
            self.assertIn("Debian maintains", result["content"])

    def test_cli_stdout_default_and_output_write(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = fake_root(tmp)
            out = Path(tmp) / "var/lib/afo/owned-files.txt"
            rc = owned.main(["--root", str(root), "--output", str(out)])
            self.assertEqual(rc, 0)
            self.assertIn("/etc/afo-release", out.read_text())

    def test_empty_root_generates_header_only(self):
        with tempfile.TemporaryDirectory() as tmp:
            result = owned.generate(tmp, when=WHEN)
            self.assertEqual(result["paths"], [])
            self.assertTrue(result["content"].startswith("#"))


if __name__ == "__main__":
    unittest.main()
