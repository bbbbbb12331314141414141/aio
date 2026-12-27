"""Regression tests: AFO Settings overlapping text (2026-12-26).

Root causes fixed: fixed-height AFOCards clipping wrapped text, a
detailed-settings card whose content bypassed the card slot (height 0,
lines overlapped the action buttons), a non-scrolling sidebar whose
13 categories overflowed the window, Network content shifted under
the sidebar, and long labels/values with no wrap/elide.
"""
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
SETTINGS = ROOT / "desktop/afo-settings/Main.qml"
BRAND = ROOT / "desktop/afo-brand"
SHIPPED = ROOT / "build/common/includes.chroot/usr/share/afo"


class SettingsLayoutTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.main = SETTINGS.read_text()

    def test_no_fixed_height_cards_in_settings(self):
        for fixed in ("height: 132", "height: 250", "height: 110"):
            self.assertNotIn(fixed, self.main)

    def test_card_height_follows_content(self):
        card = (BRAND / "components/AFOCard.qml").read_text()
        self.assertIn("implicitHeight: layout.implicitHeight", card)
        self.assertIn("height: childrenRect.height", card)

    def test_detailed_panel_uses_card_content_slot(self):
        self.assertIn("showTitle: false\n                            content: Column", self.main)

    def test_sidebar_and_panels_scroll(self):
        # sidebar + appearance/wallpaper/network/sound/system/about
        self.assertGreaterEqual(self.main.count("Flickable {"), 7)
        self.assertIn("id: sidebarColumn", self.main)

    def test_long_text_wraps_or_elides(self):
        sidebar = (BRAND / "components/AFOSidebarItem.qml").read_text()
        self.assertIn("elide: Text.ElideRight", sidebar)
        self.assertIn("Layout.fillWidth: true", self.main)  # network/about rows
        self.assertGreaterEqual(self.main.count("wrapMode: Text.WordWrap"), 8)

    def test_responsive_widths(self):
        self.assertIn("Math.min(420, parent.width)", self.main)   # volume slider
        self.assertIn("Math.min(320, parent.width)", self.main)   # wifi password
        self.assertIn("Math.max(1, Math.floor(", self.main)       # wallpaper grid
        self.assertIn("minimumWidth: 640", self.main)

    def test_shipped_copies_match_source(self):
        pairs = [
            (SETTINGS, SHIPPED / "afo-settings/Main.qml"),
            (BRAND / "AFOTheme.qml", SHIPPED / "afo-brand/AFOTheme.qml"),
            (BRAND / "tokens.json", SHIPPED / "afo-brand/tokens.json"),
        ]
        for name in ("AFOCard", "AFOChip", "AFOHeader",
                     "AFOSectionTitle", "AFOSidebarItem"):
            pairs.append((BRAND / f"components/{name}.qml",
                          SHIPPED / f"afo-brand/components/{name}.qml"))
        for src, shipped in pairs:
            self.assertEqual(src.read_bytes(), shipped.read_bytes(), str(src))


if __name__ == "__main__":
    unittest.main()
