"""Tests for the AFO Plymouth boot splash theme.

Regression coverage for the ISO 8b8893eb live boot failure: plymouthd
SEGV'd in script_lib_image_setup (status=11/SEGV) and
plymouth-start.service failed, so no splash rendered. Root cause:
afo.plymouth put ImageDir/ScriptFile directly under [Plymouth Theme]
with no [script] section header, so the script plugin read a null
ImageDir. Every stock Debian script theme (emerald, ceratopsian, ...)
puts those two keys under a [script] section; these tests pin that
format, the script's image references, and its window-dimension use.

Run only this component's tests with:
    python3 -m unittest discover -s tests/boot -v
"""

import configparser
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE_DIR = ROOT / "desktop/afo-boot/plymouth"
STAGED_DIR = (
    ROOT
    / "build/common/includes.chroot/usr/share/plymouth/themes/afo"
)
THEME_FILES = (
    "afo.plymouth",
    "afo.script",
    "background.png",
    "emblem.png",
    "bar-segment.png",
)


def parse_theme(path):
    parser = configparser.ConfigParser(interpolation=None)
    parser.optionxform = str  # Plymouth keys are case-sensitive
    parser.read(path, encoding="utf-8")
    return parser


class PlymouthThemeTests(unittest.TestCase):
    def assert_theme_format(self, theme_dir):
        parser = parse_theme(theme_dir / "afo.plymouth")
        self.assertEqual(
            parser.get("Plymouth Theme", "ModuleName"), "script"
        )
        # The crash: ImageDir/ScriptFile must live under [script],
        # exactly as in the stock emerald/ceratopsian themes. Under
        # [Plymouth Theme] the script plugin never sees them and
        # plymouthd segfaults on a null ImageDir.
        self.assertTrue(
            parser.has_section("script"),
            f"{theme_dir}/afo.plymouth lacks the [script] section header",
        )
        self.assertFalse(parser.has_option("Plymouth Theme", "ImageDir"))
        self.assertFalse(parser.has_option("Plymouth Theme", "ScriptFile"))
        self.assertEqual(
            parser.get("script", "ImageDir"),
            "/usr/share/plymouth/themes/afo",
        )
        self.assertEqual(
            parser.get("script", "ScriptFile"),
            "/usr/share/plymouth/themes/afo/afo.script",
        )
        self.assertTrue((theme_dir / "afo.script").is_file())

    def test_source_theme_has_script_section(self):
        self.assert_theme_format(SOURCE_DIR)

    def test_staged_theme_has_script_section(self):
        self.assert_theme_format(STAGED_DIR)

    def test_staged_copies_are_byte_identical_to_source(self):
        for name in THEME_FILES:
            self.assertEqual(
                (SOURCE_DIR / name).read_bytes(),
                (STAGED_DIR / name).read_bytes(),
                f"staged {name} differs from desktop/afo-boot/plymouth/{name}",
            )

    def test_every_image_the_script_loads_exists(self):
        script = (SOURCE_DIR / "afo.script").read_text(encoding="utf-8")
        images = re.findall(r'Image\("([^"]+)"\)', script)
        self.assertGreaterEqual(len(images), 3)
        for image in images:
            for theme_dir in (SOURCE_DIR, STAGED_DIR):
                self.assertTrue(
                    (theme_dir / image).is_file(),
                    f"afo.script loads {image}, missing in {theme_dir}",
                )

    def test_script_uses_correct_window_dimensions(self):
        # X coordinates derive from the window width, Y coordinates
        # from the window height (bar_y from GetWidth would place the
        # progress bar off-screen on a typical landscape display).
        script = (SOURCE_DIR / "afo.script").read_text(encoding="utf-8")
        for line in script.splitlines():
            code = line.split("//", 1)[0]
            if "SetX(" in code or re.search(r"\b\w*_x\s*=", code):
                self.assertNotIn("Window.GetHeight", code, line)
            if "SetY(" in code or re.search(r"\b\w*_y\s*=", code):
                self.assertNotIn("Window.GetWidth", code, line)
        bar_y = re.search(r"^bar_y\s*=.*$", script, re.MULTILINE)
        self.assertIsNotNone(bar_y)
        self.assertIn("Window.GetHeight()", bar_y.group(0))


if __name__ == "__main__":
    unittest.main()
