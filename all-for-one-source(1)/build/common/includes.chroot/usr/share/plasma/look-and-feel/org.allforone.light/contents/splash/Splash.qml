// Splash.qml -- All For One Plasma KSplash theme (AFO Light).
// Original AFO branding: emblem, wordmark text and a red/gold/green
// progress bar on the AFO navy (dark) / white (light) background.
// ksplashqml drives `stage` from 1 to 6 as Plasma starts; the bar
// fills with it. This is the Plasma session splash, distinct from
// the Plymouth boot splash.
import QtQuick

Rectangle {
    id: root
    color: "#F5F7FA"
    property int stage: 1
    onStageChanged: progress.width = track.width * Math.min(stage, 6) / 6

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#E8EEF5" }
            GradientStop { position: 1.0; color: "#F5F7FA" }
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: 18

        Image {
            anchors.horizontalCenter: parent.horizontalCenter
            source: "afo-emblem.png"
            width: 160
            height: 160
            fillMode: Image.PreserveAspectFit
            smooth: true
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "ALL FOR ONE"
            color: "#0B1E3A"
            font.pixelSize: 34
            font.bold: true
            font.letterSpacing: 6
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "One system. Every user."
            color: "#5A6B80"
            font.pixelSize: 15
        }

        Item {
            id: track
            anchors.horizontalCenter: parent.horizontalCenter
            width: 320
            height: 6

            Rectangle {
                anchors.fill: parent
                radius: 3
                color: "#D9E2EC"
            }
            Rectangle {
                id: progress
                height: parent.height
                width: parent.width / 6
                radius: 3
                color: "#E63946"
                Behavior on width { NumberAnimation { duration: 350 } }
            }
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8
            Rectangle { width: 10; height: 10; radius: 5; color: "#E63946" }
            Rectangle { width: 10; height: 10; radius: 5; color: "#FFC53D" }
            Rectangle { width: 10; height: 10; radius: 5; color: "#2ECC71" }
        }
    }
}
