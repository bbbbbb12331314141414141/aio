"""Tests for the AFO Dark / AFO Light themes.

Adrian: custom AFO branded light AND dark themes instead of the
default Breeze Dark/Light, the AFO logo in the taskbar where the KDE
logo is (Kickoff launcher icon), and a custom Plasma splash instead
of the default. Original AFO branding only (navy #0B1E3A/#071426,
red #E63946, green #2ECC71, gold #FFC53D, white #F5F7FA, muted
#9FB3C8, emblem afo-emblem); no Debian package is forked -- the
Breeze widget style/icon/decoration engines remain Debian's and are
recolored by the AFO color schemes.

Pinned here: complete AFODark/AFOLight color schemes, Plasma desktop
themes, both look-and-feel packages (dark default + light) pointing
at the AFO scheme/theme/KSplash, dark defaults in kdeglobals/
plasmarc/ksplashrc (xdg + skel), Kickoff icon=afo-emblem in the
seeded appletsrc and the layout script, the KSplash Splash.qml in
both packages, desktop/afo-themes sources byte-identical to the
includes.chroot copies, the branding-updater allowlist covering the
new paths (and still refusing Breeze/Debian scheme names), AFO
Settings switching AFODark/AFOLight, and no BreezeDark/BreezeLight
default anywhere in the shipped defaults.

Run only this component's tests with:
    python3 -m unittest discover -s tests/desktop -v
"""

import configparser
import json
import stat
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
INC = ROOT / "build/common/includes.chroot"
SRC = ROOT / "desktop/afo-themes"

COLOR_KEYS = {
    "BackgroundAlternate", "BackgroundNormal", "DecorationFocus",
    "DecorationHover", "ForegroundActive", "ForegroundInactive",
    "ForegroundLink", "ForegroundNegative", "ForegroundNeutral",
    "ForegroundNormal", "ForegroundPositive", "ForegroundVisited",
}
COLOR_SECTIONS = {
    "Colors:Button", "Colors:Complementary", "Colors:Header",
    "Colors:Header | Inactive", "Colors:Selection", "Colors:Tooltip",
    "Colors:View", "Colors:Window",
}
# AFO palette as KDE "r,g,b" triples.
NAVY, NAVY_DARK = "11,30,58", "7,20,38"
RED, GREEN, GOLD = "230,57,70", "46,204,113", "255,197,61"
WHITE, MUTED = "245,247,250", "159,179,200"

VARIANTS = {
    True: dict(scheme="AFODark", lnf="org.allforone.desktop",
               icons="breeze-dark", wallpaper="AFOHeroDark"),
    False: dict(scheme="AFOLight", lnf="org.allforone.light",
                icons="breeze", wallpaper="AFOHeroLight"),
}


def parse_kconfig(path):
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


class ColorSchemeTests(unittest.TestCase):
    def test_complete_afo_color_schemes(self):
        for dark, v in VARIANTS.items():
            for path in (INC / f"usr/share/color-schemes/{v['scheme']}.colors",
                         INC / f"usr/share/plasma/desktoptheme/{v['scheme']}/colors"):
                scheme = parse_kconfig(path)
                self.assertTrue(COLOR_SECTIONS <= set(scheme.sections()),
                                f"{path}: missing color sections")
                for section in COLOR_SECTIONS:
                    self.assertEqual(set(scheme[section]), COLOR_KEYS,
                                     f"{path} [{section}] keys")
                    for value in scheme[section].values():
                        parts = value.split(",")
                        self.assertEqual(len(parts), 3, f"{path}: {value}")
                        self.assertTrue(all(0 <= int(p) <= 255 for p in parts))
                for section in ("ColorEffects:Disabled", "ColorEffects:Inactive",
                                "General", "KDE", "WM"):
                    self.assertIn(section, scheme.sections(), path)
                self.assertEqual(scheme.get("General", "ColorScheme"), v["scheme"])
                # AFO palette is actually in there.
                text = path.read_text(encoding="utf-8")
                for triple in (NAVY, RED, GREEN, GOLD, WHITE, MUTED):
                    self.assertIn(triple, text, f"{path}: palette {triple}")
                if dark:
                    self.assertIn(NAVY_DARK, text)
                    self.assertEqual(
                        scheme.get("Colors:Window", "BackgroundNormal"), NAVY)
                    self.assertEqual(
                        scheme.get("Colors:View", "BackgroundNormal"), NAVY_DARK)
                    self.assertEqual(
                        scheme.get("Colors:Window", "ForegroundNormal"), WHITE)
                else:
                    self.assertEqual(
                        scheme.get("Colors:Window", "BackgroundNormal"), WHITE)
                    self.assertEqual(
                        scheme.get("Colors:Window", "ForegroundNormal"), NAVY)
                    # Branded navy header/tooltip bars in light too.
                    self.assertEqual(
                        scheme.get("Colors:Header", "BackgroundNormal"), NAVY)


class DesktopThemeAndLookAndFeelTests(unittest.TestCase):
    def test_desktop_themes(self):
        for v in VARIANTS.values():
            theme = INC / f"usr/share/plasma/desktoptheme/{v['scheme']}"
            meta = json.loads((theme / "metadata.json").read_text())
            self.assertEqual(meta["KPackageStructure"], "Plasma/Theme")
            self.assertEqual(meta["KPlugin"]["Id"], v["scheme"])
            self.assertTrue((theme / "colors").is_file())

    def test_look_and_feel_packages_point_at_afo(self):
        for v in VARIANTS.values():
            lnf = INC / f"usr/share/plasma/look-and-feel/{v['lnf']}"
            meta = json.loads((lnf / "metadata.json").read_text())
            self.assertEqual(meta["KPackageStructure"], "Plasma/LookAndFeel")
            self.assertEqual(meta["KPlugin"]["Id"], v["lnf"])
            defaults = parse_kconfig(lnf / "contents/defaults")
            self.assertEqual(
                defaults.get("kdeglobals | General", "ColorScheme"), v["scheme"])
            self.assertEqual(defaults.get("plasmarc | Theme", "name"), v["scheme"])
            self.assertEqual(defaults.get("KSplash", "Theme"), v["lnf"])
            self.assertEqual(defaults.get("Wallpaper", "Image"), v["wallpaper"])
            self.assertEqual(
                defaults.get("kdeglobals | Icons", "Theme"), v["icons"])
            # KSplash splash ships in the package the defaults name.
            splash = lnf / "contents/splash/Splash.qml"
            self.assertTrue(splash.is_file(), splash)
            qml = splash.read_text(encoding="utf-8")
            self.assertIn("afo-emblem.png", qml)
            self.assertIn("ALL FOR ONE", qml)
            self.assertIn("stage", qml)
            self.assertTrue((lnf / "contents/splash/afo-emblem.png").is_file())
            self.assertTrue((lnf / "contents/previews/preview.png").is_file())
            layout = (lnf / "contents/layouts"
                      / "org.kde.plasma.desktop-layout.js").read_text()
            self.assertIn("org.kde.plasma.kickoff", layout)
            self.assertIn('writeConfig("icon", "afo-emblem")', layout)


class DefaultTests(unittest.TestCase):
    def test_dark_defaults_xdg_and_skel(self):
        for base in ("etc/xdg", "etc/skel/.config"):
            kdeglobals = parse_kconfig(INC / base / "kdeglobals")
            self.assertEqual(kdeglobals.get("General", "ColorScheme"), "AFODark")
            self.assertEqual(kdeglobals.get("KDE", "LookAndFeelPackage"),
                             "org.allforone.desktop")
            plasmarc = parse_kconfig(INC / base / "plasmarc")
            self.assertEqual(plasmarc.get("Theme", "name"), "AFODark")
            ksplashrc = parse_kconfig(INC / base / "ksplashrc")
            self.assertEqual(ksplashrc.get("KSplash", "Theme"),
                             "org.allforone.desktop")
        for name in ("kdeglobals", "plasmarc", "ksplashrc"):
            self.assertEqual((INC / "etc/xdg" / name).read_bytes(),
                             (INC / "etc/skel/.config" / name).read_bytes(), name)

    def test_kickoff_icon_is_afo_emblem(self):
        for base in ("etc/xdg", "etc/skel/.config"):
            appletsrc = parse_kconfig(
                INC / base / "plasma-org.kde.plasma.desktop-appletsrc")
            self.assertEqual(
                appletsrc.get("Containments | 2 | Applets | 3", "plugin"),
                "org.kde.plasma.kickoff")
            self.assertEqual(
                appletsrc.get(
                    "Containments | 2 | Applets | 3 | Configuration | General",
                    "icon"),
                "afo-emblem", f"{base}: kickoff icon is not the AFO emblem")
            # Panel layout itself must not regress.
            self.assertEqual(
                appletsrc.get("Containments | 2 | General", "AppletOrder"),
                "3;4;5;6;7;8;9")

    def test_no_breeze_dark_or_light_defaults(self):
        shipped = [
            INC / "etc/xdg/kdeglobals", INC / "etc/skel/.config/kdeglobals",
            INC / "etc/xdg/plasmarc", INC / "etc/xdg/ksplashrc",
        ] + [INC / f"usr/share/plasma/look-and-feel/{v['lnf']}/contents/defaults"
             for v in VARIANTS.values()]
        for path in shipped:
            text = path.read_text(encoding="utf-8")
            self.assertNotIn("BreezeDark", text, path)
            self.assertNotIn("BreezeLight", text, path)
            self.assertNotIn("org.kde.Breeze", text, path)


class SyncAndAllowlistTests(unittest.TestCase):
    # desktop/afo-themes/<rel> <-> includes.chroot destination.
    SYNC = (
        [(f"color-schemes/{s}.colors", f"usr/share/color-schemes/{s}.colors")
         for s in ("AFODark", "AFOLight")]
        + [(f"desktoptheme/{s}/{f}", f"usr/share/plasma/desktoptheme/{s}/{f}")
           for s in ("AFODark", "AFOLight") for f in ("metadata.json", "colors")]
        + [(f"look-and-feel/{lnf}/{f}",
            f"usr/share/plasma/look-and-feel/{lnf}/{f}")
           for lnf in ("org.allforone.desktop", "org.allforone.light")
           for f in ("metadata.json", "contents/defaults",
                     "contents/layouts/org.kde.plasma.desktop-layout.js",
                     "contents/previews/preview.png",
                     "contents/splash/Splash.qml",
                     "contents/splash/afo-emblem.png")]
    )

    def test_desktop_sources_match_includes_copies(self):
        for src_rel, inc_rel in self.SYNC:
            src, inc = SRC / src_rel, INC / inc_rel
            self.assertTrue(src.is_file(), src)
            self.assertTrue(inc.is_file(), inc)
            self.assertEqual(src.read_bytes(), inc.read_bytes(), src_rel)
            self.assertEqual(stat.S_IMODE(inc.stat().st_mode), 0o644, inc_rel)

    def test_branding_updater_allowlist_covers_new_paths(self):
        for rel in ("system/afo-update/afo-branding-update",
                    "build/common/includes.chroot/usr/local/bin/afo-branding-update"):
            text = (ROOT / rel).read_text(encoding="utf-8")
            for prefix in (
                "usr/share/plasma/look-and-feel/org.allforone.desktop/",
                "usr/share/plasma/look-and-feel/org.allforone.light/",
                "usr/share/plasma/desktoptheme/AFODark/",
                "usr/share/plasma/desktoptheme/AFOLight/",
                "usr/share/color-schemes/AFO",
                "etc/xdg/plasmarc", "etc/xdg/ksplashrc",
                "etc/skel/.config/plasmarc", "etc/skel/.config/ksplashrc",
            ):
                self.assertIn(f'"{prefix}"', text, f"{rel}: {prefix}")
            # Narrow: no blanket color-schemes/desktoptheme/look-and-feel
            # prefix that could overwrite Debian/Breeze themes, and the
            # trust root stays denied.
            self.assertNotIn('"usr/share/color-schemes/"', text)
            self.assertNotIn('"usr/share/plasma/desktoptheme/"', text)
            self.assertNotIn('"usr/share/plasma/look-and-feel/"', text)
            self.assertIn('"usr/libexec/afo-branding-autoapply"', text)


class SettingsToggleTests(unittest.TestCase):
    def test_settings_switches_afo_dark_light_not_breeze(self):
        cpp = (ROOT / "desktop/afo-settings/AfoBackend.cpp").read_text()
        self.assertIn("applyAppearance", cpp)
        self.assertIn('"AFODark"', cpp)
        self.assertIn('"AFOLight"', cpp)
        self.assertIn("plasma-apply-colorscheme", cpp)
        self.assertIn("plasma-apply-desktoptheme", cpp)
        self.assertNotIn("BreezeDark", cpp)
        self.assertNotIn("BreezeLight", cpp)
        qml = (ROOT / "desktop/afo-settings/Main.qml").read_text()
        self.assertIn("applyAppearance(dark)", qml)
        self.assertEqual(
            qml,
            (INC / "usr/share/afo/afo-settings/Main.qml").read_text(),
            "includes.chroot Main.qml out of sync with desktop source")


if __name__ == "__main__":
    unittest.main()
