// AFOHeader.qml — App title bar: emblem, title, subtitle, and a search slot.
import QtQuick
import QtQuick.Layouts
import AFO.Brand 1.0

Rectangle {
    id: header
    property alias title: titleText.text
    property alias subtitle: subtitleText.text
    property alias searchContent: searchSlot.children
    property bool showSearch: true

    height: AFOTheme.headerHeight
    color: AFOTheme.navyDark

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: AFOTheme.spacingMd
        anchors.rightMargin: AFOTheme.spacingMd
        spacing: AFOTheme.spacingSm

        Image {
            source: "../assets/afo-emblem.svg"
            sourceSize.width: AFOTheme.iconSizeLarge
            sourceSize.height: AFOTheme.iconSizeLarge
            Layout.alignment: Qt.AlignVCenter
        }

        ColumnLayout {
            spacing: 0
            Layout.alignment: Qt.AlignVCenter
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Text {
                id: titleText
                font.family: AFOTheme.fontFamilyDisplay
                font.pixelSize: AFOTheme.fontHeading
                font.bold: true
                color: AFOTheme.textPrimary
                Layout.fillWidth: true
                elide: Text.ElideRight
                maximumLineCount: 1
            }
            Text {
                id: subtitleText
                font.family: AFOTheme.fontFamily
                font.pixelSize: AFOTheme.fontCaption
                color: AFOTheme.textMuted
                Layout.fillWidth: true
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }

        Item { Layout.fillWidth: true }

        Item {
            id: searchSlot
            visible: header.showSearch
            Layout.preferredWidth: 280
            Layout.minimumWidth: 120
            Layout.maximumWidth: 280
            Layout.preferredHeight: AFOTheme.buttonHeightSmall
            Layout.alignment: Qt.AlignVCenter
        }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: AFOTheme.navyBorder
    }
}
