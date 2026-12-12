// AFOButton.qml — Primary / secondary / danger action button.
import QtQuick
import QtQuick.Controls
import AFO.Brand 1.0

Button {
    id: control
    property string variant: "primary"   // "primary" | "secondary" | "danger" | "ghost"
    property bool small: false

    implicitHeight: small ? AFOTheme.buttonHeightSmall : AFOTheme.buttonHeight
    implicitWidth: Math.max(96, contentItem.implicitWidth + AFOTheme.spacingLg * 2)
    hoverEnabled: true

    background: Rectangle {
        radius: AFOTheme.radiusMd
        color: {
            if (!control.enabled) return AFOTheme.navyLight
            switch (control.variant) {
            case "secondary": return control.hovered ? AFOTheme.navyLight : AFOTheme.surface
            case "danger": return control.pressed ? AFOTheme.heroRedDark : AFOTheme.heroRed
            case "ghost": return control.hovered ? AFOTheme.navyLight : "transparent"
            default: return control.pressed ? AFOTheme.heroRedDark : (control.hovered ? Qt.lighter(AFOTheme.heroRed, 1.15) : AFOTheme.heroRed)
            }
        }
        border.width: control.variant === "ghost" ? 1 : 0
        border.color: AFOTheme.navyBorder
    }

    contentItem: Text {
        text: control.text
        font.family: AFOTheme.fontFamily
        font.pixelSize: AFOTheme.fontBody
        font.bold: true
        color: {
            if (control.variant === "secondary" || control.variant === "ghost")
                return AFOTheme.textPrimary
            return AFOTheme.textPrimary
        }
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
}
