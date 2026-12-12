// AFOSearchField.qml — Rounded search input with a magnifier icon.
import QtQuick
import QtQuick.Controls
import AFO.Brand 1.0

TextField {
    id: field
    placeholderText: qsTr("Search…")
    font.family: AFOTheme.fontFamily
    font.pixelSize: AFOTheme.fontBody
    color: AFOTheme.textPrimary
    placeholderTextColor: AFOTheme.textMuted
    leftPadding: AFOTheme.iconSize + AFOTheme.spacingSm
    rightPadding: AFOTheme.spacingSm
    verticalAlignment: TextInput.AlignVCenter

    background: Rectangle {
        radius: AFOTheme.radiusPill
        color: AFOTheme.navyLight
        border.width: field.activeFocus ? 1 : 0
        border.color: AFOTheme.heroRed

        Image {
            source: "../assets/icon-search.svg"
            sourceSize.width: AFOTheme.iconSizeSmall
            sourceSize.height: AFOTheme.iconSizeSmall
            anchors.left: parent.left
            anchors.leftMargin: AFOTheme.spacingXs
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
