// AFOCard.qml — Elevated navy card surface with optional title.
import QtQuick
import AFO.Brand 1.0

Rectangle {
    id: card
    property alias title: titleText.text
    property alias content: contentItem.children
    property bool showTitle: true

    // Height follows content unless the caller sets an explicit height;
    // fixed heights clipped/overlapped wrapped text (Settings, 2026-12-26).
    implicitHeight: layout.implicitHeight + AFOTheme.spacingMd * 2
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
            width: parent.width
            wrapMode: Text.Wrap
        }

        Item {
            id: contentItem
            width: parent.width
            height: childrenRect.height
        }
    }
}
