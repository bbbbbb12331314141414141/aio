// AFOChip.qml — Small pill label/tag, optionally highlighted.
import QtQuick
import AFO.Brand 1.0

Rectangle {
    id: chip
    property alias text: label.text
    property bool highlighted: false
    property bool gold: false

    implicitWidth: Math.min(label.implicitWidth, 160) + AFOTheme.spacingMd
    implicitHeight: 26
    radius: AFOTheme.radiusPill
    color: {
        if (chip.gold) return AFOTheme.gold
        return chip.highlighted ? AFOTheme.heroRed : AFOTheme.navyLight
    }

    Text {
        id: label
        anchors.fill: parent
        anchors.leftMargin: AFOTheme.spacingXs
        anchors.rightMargin: AFOTheme.spacingXs
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        maximumLineCount: 1
        font.family: AFOTheme.fontFamily
        font.pixelSize: AFOTheme.fontCaption
        font.bold: true
        color: chip.gold ? AFOTheme.textDark : AFOTheme.textPrimary
    }
}
