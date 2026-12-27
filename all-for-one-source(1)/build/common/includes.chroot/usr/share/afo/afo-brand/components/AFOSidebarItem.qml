// AFOSidebarItem.qml — Navigation row for the app sidebar.
import QtQuick
import AFO.Brand 1.0

Rectangle {
    id: item
    property alias text: label.text
    property alias iconSource: icon.source
    property bool selected: false
    signal clicked

    implicitHeight: 44
    color: selected ? AFOTheme.navyLight : "transparent"
    radius: AFOTheme.radiusMd

    Rectangle {
        visible: item.selected
        width: 3
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: AFOTheme.spacingXs
        anchors.bottomMargin: AFOTheme.spacingXs
        color: AFOTheme.heroRed
        radius: 2
    }

    Row {
        anchors.fill: parent
        anchors.leftMargin: AFOTheme.spacingSm
        anchors.rightMargin: AFOTheme.spacingSm
        spacing: AFOTheme.spacingSm

        Image {
            id: icon
            sourceSize.width: AFOTheme.iconSize
            sourceSize.height: AFOTheme.iconSize
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            id: label
            font.family: AFOTheme.fontFamily
            font.pixelSize: AFOTheme.fontBody
            font.bold: item.selected
            color: item.selected ? AFOTheme.textPrimary : AFOTheme.textMuted
            anchors.verticalCenter: parent.verticalCenter
            width: item.width - AFOTheme.spacingSm * 3 - AFOTheme.iconSize
            elide: Text.ElideRight
            maximumLineCount: 1
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onClicked: item.clicked()
        onEntered: if (!item.selected) item.color = AFOTheme.surface
        onExited: if (!item.selected) item.color = "transparent"
    }
}
