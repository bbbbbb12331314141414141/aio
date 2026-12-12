// AFOCard.qml — Elevated navy card surface with optional title.
import QtQuick
import AFO.Brand 1.0

Rectangle {
    id: card
    property alias title: titleText.text
    property alias content: contentItem.children
    property bool showTitle: true

    color: AFOTheme.surface
    radius: AFOTheme.radiusLg
    border.width: 1
    border.color: AFOTheme.navyBorder

    Column {
        id: layout
        anchors.fill: parent
        anchors.margins: AFOTheme.spacingMd
        spacing: AFOTheme.spacingSm

        Text {
            id: titleText
            visible: card.showTitle
            font.family: AFOTheme.fontFamily
            font.pixelSize: AFOTheme.fontHeading
            font.bold: true
            color: AFOTheme.textPrimary
        }

        Item {
            id: contentItem
            width: parent.width
            height: parent.height - (card.showTitle ? titleText.height + layout.spacing : 0)
        }
    }
}
