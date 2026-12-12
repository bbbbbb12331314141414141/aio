// AFOChip.qml — Small pill label/tag, optionally highlighted.
import QtQuick
import AFO.Brand 1.0

Rectangle {
    id: chip
    property alias text: label.text
    property bool highlighted: false
    property bool gold: false

    implicitWidth: label.implicitWidth + AFOTheme.spacingMd
    implicitHeight: 26
    radius: AFOTheme.radiusPill
    color: {
        if (chip.gold) return AFOTheme.gold
        return chip.highlighted ? AFOTheme.heroRed : AFOTheme.navyLight
    }

    Text {
        id: label
        anchors.centerIn: parent
        font.family: AFOTheme.fontFamily
        font.pixelSize: AFOTheme.fontCaption
        font.bold: true
        color: chip.gold ? AFOTheme.textDark : AFOTheme.textPrimary
    }
}
