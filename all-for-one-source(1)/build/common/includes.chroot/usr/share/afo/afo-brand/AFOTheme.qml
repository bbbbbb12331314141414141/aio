// AFOTheme.qml — All For One design tokens as a QtQuick singleton.
// Single source of truth for QML apps; mirrors tokens.json — keep both in sync.
// Import with: import AFO.Brand 1.0   then use AFOTheme.navy, AFOTheme.spacingMd, ...
pragma Singleton
import QtQuick

QtObject {
    id: theme

    // -- Colors ------------------------------------------------------------
    readonly property color navy: "#0B1E3A"        // primary background
    readonly property color navyDark: "#071426"     // darker navy (window/sidebar)
    readonly property color navyLight: "#14305C"    // elevated navy surface
    readonly property color navyBorder: "#1E3A5F"   // borders / dividers on navy
    readonly property color heroRed: "#E63946"      // primary action / hero accent
    readonly property color heroRedDark: "#D62828"  // hero red pressed state
    readonly property color accentGreen: "#2ECC71"  // success / accent green
    readonly property color accentGreenDark: "#1FA855"
    readonly property color gold: "#FFC53D"         // highlight / warning / star
    readonly property color textPrimary: "#F5F7FA"  // primary text on dark
    readonly property color textMuted: "#9FB3C8"    // secondary text on dark
    readonly property color textDark: "#0B1E3A"     // text on gold/green accents
    readonly property color surface: "#10294D"      // card / panel surface
    readonly property color surfaceLight: "#F5F7FA" // light surface
    readonly property color danger: "#E63946"
    readonly property color warning: "#FFC53D"
    readonly property color success: "#2ECC71"
    readonly property color info: "#4FA8FF"

    // -- Typography ---------------------------------------------------------
    readonly property string fontFamily: "Inter, Noto Sans, DejaVu Sans, sans-serif"
    readonly property string fontFamilyDisplay: "Archivo Black, Inter, Noto Sans, sans-serif"
    readonly property int fontDisplay: 40
    readonly property int fontTitle: 28
    readonly property int fontHeading: 20
    readonly property int fontSubtitle: 16
    readonly property int fontBody: 14
    readonly property int fontCaption: 12
    readonly property int fontSmall: 11

    // -- Spacing ------------------------------------------------------------
    readonly property int spacingXxs: 4
    readonly property int spacingXs: 8
    readonly property int spacingSm: 12
    readonly property int spacingMd: 16
    readonly property int spacingLg: 24
    readonly property int spacingXl: 32
    readonly property int spacingXxl: 48

    // -- Radii --------------------------------------------------------------
    readonly property int radiusSm: 6
    readonly property int radiusMd: 10
    readonly property int radiusLg: 16
    readonly property int radiusPill: 999

    // -- Sizing -------------------------------------------------------------
    readonly property int buttonHeight: 40
    readonly property int buttonHeightSmall: 32
    readonly property int headerHeight: 56
    readonly property int sidebarWidth: 220
    readonly property int iconSize: 20
    readonly property int iconSizeSmall: 16
    readonly property int iconSizeLarge: 28
}
