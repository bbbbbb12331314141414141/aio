"""Tests for the AFO hero-dark default wallpaper mechanism.

Regression coverage for the ISO 8b8893eb live boot: the desktop showed
the stock KDE purple "Next" wallpaper, not AFO hero-dark, and no AFO
wallpaper existed under /usr/share/wallpapers/ in the guest. The old
mechanism only set Image=file:///usr/share/afo/wallpapers/... in the
seeded appletsrc; a freshly created desktop containment (the seeded
one has an empty activityId) takes its wallpaper from the active
look-and-feel package's contents/defaults [Wallpaper] Image instead
(org.kde.breezedark.desktop: Image=Next, org.debian.desktop:
Image=DebianTheme, plasma-workspace 6.3.6 in the Debian Trixie
chroot).

The fix sets the default at that source: AFO ships the AFOHeroDark
wallpaper KPackage under /usr/share/wallpapers/ (same structure as
the stock Next package), its own look-and-feel package
org.allforone.desktop whose contents/defaults are the AFO Dark
theme's with Image=AFOHeroDark, kdeglobals selecting that package, and the seeded
appletsrc naming the package. These tests pin every link in that
chain so a rename on one side cannot silently break the default.

Run only this component's tests with:
    python3 -m unittest discover -s tests/desktop -v
"""

import configparser
import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
INCLUDES = ROOT / "build/common/includes.chroot"
WALLPAPERS = INCLUDES / "usr/share/wallpapers"
LNF = INCLUDES / "usr/share/plasma/look-and-feel/org.allforone.desktop"
APPLETSRC_COPIES = (
    INCLUDES / "etc/skel/.config/plasma-org.kde.plasma.desktop-appletsrc",
    INCLUDES / "etc/xdg/plasma-org.kde.plasma.desktop-appletsrc",
)
KDEGLOBALS_COPIES = (
    INCLUDES / "etc/skel/.config/kdeglobals",
    INCLUDES / "etc/xdg/kdeglobals",
)
# Wallpaper KPackage id -> raw PNG that must stay in the brand dir
# (the AFO Settings app lists wallpapers from /usr/share/afo/wallpapers/).
PACKAGES = {
    "AFOHeroDark": "afo-hero-dark.png",
    "AFOHeroLight": "afo-hero-light.png",
    "AFOSubtle": "afo-subtle.png",
}
PNG_MAGIC = b"\x89PNG\r\n\x1a\n"
JPEG_MAGIC = b"\xff\xd8\xff"
# CC0 photo wallpaper set (Adrian 2027-01-01: more wallpaper options,
# traditional Japanese scenery among other cultures, wallpapers for
# all types of people and cultures). KPackage id -> brand-dir JPG.
# Every photo is CC0 1.0; see CREDITS.md alongside the brand copies.
PHOTO_PACKAGES = {
    "AFOJapanFujiPagoda": "afo-japan-fuji-pagoda.jpg",
    "AFOJapanFushimiInari": "afo-japan-fushimi-inari.jpg",
    "AFOJapanArashiyamaBamboo": "afo-japan-arashiyama-bamboo.jpg",
    "AFOKoreaGwanghwamun": "afo-korea-gwanghwamun.jpg",
    "AFOChinaGreatWall": "afo-china-great-wall.jpg",
    "AFOCambodiaAngkorWat": "afo-cambodia-angkor-wat.jpg",
    "AFOIndiaTajMahal": "afo-india-taj-mahal.jpg",
    "AFOTurkiyeHagiaSophia": "afo-turkiye-hagia-sophia.jpg",
    "AFOCzechiaPragueSunrise": "afo-czechia-prague-sunrise.jpg",
    "AFOSloveniaLakeBohinj": "afo-slovenia-lake-bohinj.jpg",
    "AFONorwayLofotenAurora": "afo-norway-lofoten-aurora.jpg",
    "AFOSouthAfricaSavanna": "afo-south-africa-savanna.jpg",
    "AFOSaharaDunes": "afo-sahara-dunes.jpg",
    "AFOPeruMachuPicchu": "afo-peru-machu-picchu.jpg",
    "AFONavajoMonumentValley": "afo-navajo-monument-valley.jpg",
    "AFONewZealandMilfordSound": "afo-new-zealand-milford-sound.jpg",
    "AFOSouthAfricaCapeOfGoodHope": "afo-south-africa-cape-of-good-hope.jpg",
    "AFOAbstractColorSigns": "afo-abstract-color-signs.jpg"
}


def parse_kconfig(path):
    # KConfig files: '#' comments, case-sensitive keys, and nested
    # groups written as [A][B][C]. configparser cannot model nested
    # groups directly, so flatten "[A][B]" into the section name "A][B"
    # by treating the whole bracket run as one header.
    text = path.read_text(encoding="utf-8")
    lines = []
    for line in text.splitlines():
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            lines.append("[" + stripped[1:-1].replace("][", " | ") + "]")
        else:
            lines.append(line)
    parser = configparser.ConfigParser(interpolation=None)
    parser.optionxform = str
    parser.read_string("\n".join(lines))
    return parser


class WallpaperPackageTests(unittest.TestCase):
    def test_packages_match_stock_kpackage_structure(self):
        # Stock Next package: metadata.json (KPlugin.Id == directory
        # name) + contents/images/<resolution>.png.
        for pkg, raw_png in PACKAGES.items():
            pkg_dir = WALLPAPERS / pkg
            meta = json.loads((pkg_dir / "metadata.json").read_text())
            self.assertEqual(meta["KPlugin"]["Id"], pkg)
            self.assertTrue(meta["KPlugin"]["Name"])
            image = pkg_dir / "contents/images/1920x1080.png"
            self.assertTrue(image.is_file(), f"{pkg}: missing {image}")
            self.assertEqual(image.read_bytes()[:8], PNG_MAGIC)
            screenshot = pkg_dir / "contents/screenshot.png"
            self.assertTrue(screenshot.is_file(), f"{pkg}: no screenshot")
            # Package image is the same artwork as the brand-dir PNG,
            # and the brand-dir copy stays for the Settings app.
            brand = INCLUDES / "usr/share/afo/wallpapers" / raw_png
            self.assertTrue(brand.is_file(), f"brand wallpaper {raw_png} gone")
            self.assertEqual(image.read_bytes(), brand.read_bytes())


class PhotoWallpaperPackageTests(unittest.TestCase):
    def test_photo_packages_structure_and_credits(self):
        credits = (
            INCLUDES
            / "usr/share/afo/afo-brand/wallpapers/CREDITS.md"
        ).read_text(encoding="utf-8")
        doc_credits = (
            INCLUDES / "usr/share/doc/afo/WALLPAPER_CREDITS.md"
        ).read_text(encoding="utf-8")
        self.assertEqual(credits, doc_credits)
        self.assertIn(
            "https://creativecommons.org/publicdomain/zero/1.0/", credits
        )
        for pkg, raw_jpg in PHOTO_PACKAGES.items():
            pkg_dir = WALLPAPERS / pkg
            meta = json.loads((pkg_dir / "metadata.json").read_text())
            self.assertEqual(meta["KPlugin"]["Id"], pkg)
            # Picker name carries the place/culture.
            self.assertIn("—", meta["KPlugin"]["Name"], pkg)
            image = pkg_dir / "contents/images/2560x1440.jpg"
            self.assertTrue(image.is_file(), f"{pkg}: missing {image}")
            self.assertEqual(image.read_bytes()[:3], JPEG_MAGIC)
            screenshot = pkg_dir / "contents/screenshot.png"
            self.assertTrue(screenshot.is_file(), f"{pkg}: no screenshot")
            self.assertEqual(screenshot.read_bytes()[:8], PNG_MAGIC)
            # Brand-dir copy (AFO Settings picker) is identical, and the
            # desktop source copy matches too.
            brand = (
                INCLUDES / "usr/share/afo/afo-brand/wallpapers" / raw_jpg
            )
            self.assertTrue(brand.is_file(), f"brand wallpaper {raw_jpg} gone")
            self.assertEqual(image.read_bytes(), brand.read_bytes())
            source = ROOT / "desktop/afo-brand/wallpapers" / raw_jpg
            self.assertEqual(image.read_bytes(), source.read_bytes())
            # Credits name every file and its Commons source page.
            self.assertIn(raw_jpg, credits)
            self.assertIn("commons.wikimedia.org/wiki/File:", credits)

    def test_photo_set_does_not_change_default(self):
        defaults = parse_kconfig(LNF / "contents/defaults")
        self.assertEqual(defaults.get("Wallpaper", "Image"), "AFOHeroDark")


class LookAndFeelDefaultTests(unittest.TestCase):
    def test_look_and_feel_package(self):
        meta = json.loads((LNF / "metadata.json").read_text())
        self.assertEqual(meta["KPackageStructure"], "Plasma/LookAndFeel")
        self.assertEqual(meta["KPlugin"]["Id"], "org.allforone.desktop")
        self.assertTrue(
            (LNF / "contents/layouts/org.kde.plasma.desktop-layout.js").is_file()
        )
        self.assertTrue((LNF / "contents/previews/preview.png").is_file())

    def test_defaults_point_at_hero_dark_and_afo_dark(self):
        defaults = parse_kconfig(LNF / "contents/defaults")
        # The actual fix: fresh containments default to hero-dark.
        self.assertEqual(defaults.get("Wallpaper", "Image"), "AFOHeroDark")
        # AFO Dark theme, not Breeze Dark (Adrian's AFO themes).
        self.assertEqual(
            defaults.get("kdeglobals | General", "ColorScheme"), "AFODark"
        )
        self.assertEqual(defaults.get("plasmarc | Theme", "name"), "AFODark")
        self.assertEqual(
            defaults.get("kdeglobals | Icons", "Theme"), "breeze-dark"
        )
        self.assertEqual(defaults.get("KSplash", "Theme"), "org.allforone.desktop")

    def test_kdeglobals_selects_afo_look_and_feel(self):
        for path in KDEGLOBALS_COPIES:
            kdeglobals = parse_kconfig(path)
            self.assertEqual(
                kdeglobals.get("KDE", "LookAndFeelPackage"),
                "org.allforone.desktop",
                f"{path} does not select the AFO look-and-feel package",
            )
            self.assertEqual(
                kdeglobals.get("General", "ColorScheme"), "AFODark"
            )
        self.assertEqual(
            KDEGLOBALS_COPIES[0].read_bytes(), KDEGLOBALS_COPIES[1].read_bytes()
        )


class SeededLayoutTests(unittest.TestCase):
    def test_appletsrc_names_package_and_keeps_panel(self):
        for path in APPLETSRC_COPIES:
            appletsrc = parse_kconfig(path)
            self.assertEqual(
                appletsrc.get(
                    "Containments | 1 | Wallpaper | org.kde.image | General",
                    "Image",
                ),
                "AFOHeroDark",
                f"{path}: seeded wallpaper is not the AFOHeroDark package",
            )
            # Panel layout must not regress: stock default-panel applets.
            self.assertEqual(
                appletsrc.get("Containments | 2", "plugin"), "org.kde.panel"
            )
            self.assertEqual(
                appletsrc.get("Containments | 2 | General", "AppletOrder"),
                "3;4;5;6;7;8;9",
            )
        self.assertEqual(
            APPLETSRC_COPIES[0].read_bytes(), APPLETSRC_COPIES[1].read_bytes()
        )


if __name__ == "__main__":
    unittest.main()
