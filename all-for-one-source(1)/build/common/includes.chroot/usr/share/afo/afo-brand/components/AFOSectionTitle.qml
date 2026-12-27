// AFOSectionTitle.qml — Section heading with red accent bar and optional action text.
import QtQuick
import AFO.Brand 1.0

Row {
    id: section
    property alias text: label.text
    property alias actionText: actionLabel.text
    property bool showAction: false
    signal actionClicked

    spacing: AFOTheme.spacingXs

    Rectangle {
        width: 4
        height: label.height
        color: AFOTheme.heroRed
        radius: 2
        anchors.verticalCenter: parent.verticalCenter
    }

    Text {
        id: label
        font.family: AFOTheme.fontFamily
        font.pixelSize: AFOTheme.fontHeading
        font.bold: true
        color: AFOTheme.textPrimary
        width: Math.max(0, section.width - 4 - section.spacing
                        - (section.showAction
                           ? actionLabel.implicitWidth + AFOTheme.spacingSm + section.spacing
                           : 0))
        elide: Text.ElideRight
        maximumLineCount: 1
    }

    Item { width: AFOTheme.spacingSm; height: 1 }

    Text {
        id: actionLabel
        visible: section.showAction
        font.family: AFOTheme.fontFamily
        font.pixelSize: AFOTheme.fontCaption
        font.bold: true
        color: AFOTheme.gold
        anchors.verticalCenter: parent.verticalCenter

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: section.actionClicked()
        }
    }
}
