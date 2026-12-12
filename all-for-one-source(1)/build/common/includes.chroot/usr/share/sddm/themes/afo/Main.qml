// All For One — SDDM login theme (SDDM 0.20+, Qt 6).
//
// Original AFO artwork only: hero navy, starburst shield emblem,
// red/green/gold accents. No third-party images or franchise material.
// Brand palette mirrors desktop/afo-brand/tokens.json.
//
// Files expected next to this one:
//   background.png  — the hero-dark wallpaper (1920x1080)
//   afo-emblem.png  — the AFO shield emblem, rendered PNG (256x256).
//                     PNG, not SVG: the greeter may run without QtSvg,
//                     and Qt's SVG image plugin is not guaranteed present.
//   afo-emblem.svg / afo-wordmark.svg — kept as sources for reference.

import QtQuick 2.15
import SddmComponents 2.0

Rectangle {
    id: root
    color: "#071426"

    // Brand palette (tokens.json)
    readonly property color afoNavy: "#0B1E3A"
    readonly property color afoNavyDark: "#071426"
    readonly property color afoNavyLight: "#14305C"
    readonly property color afoBorder: "#1E3A5F"
    readonly property color afoRed: "#E63946"
    readonly property color afoGreen: "#2ECC71"
    readonly property color afoGold: "#FFC53D"
    readonly property color afoWhite: "#F5F7FA"
    readonly property color afoMuted: "#9FB3C8"

    property int selectedUserIndex: userModel.lastIndex >= 0 ? userModel.lastIndex : 0

    TextConstants { id: textConstants }

    function doLogin() {
        errorLabel.text = ""
        sddm.login(nameField.text, passwordField.text, sessionBox.index)
    }

    function selectUser(index, userName) {
        root.selectedUserIndex = index
        nameField.text = userName
        passwordField.focus = true
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            errorLabel.text = textConstants.loginFailed
            passwordField.text = ""
            passwordField.focus = true
        }
    }

    // --- Background: hero-dark wallpaper, slightly dimmed for legibility ---
    Image {
        id: backgroundImage
        anchors.fill: parent
        source: config.background
        fillMode: Image.PreserveAspectCrop
        smooth: true
    }
    Rectangle {
        anchors.fill: parent
        color: afoNavyDark
        opacity: 0.30
    }

    // --- Top bar: clock / date ---
    // Note: no keyboard-layout selector. SDDM's ComboBox default delegate
    // expects model items with a "name" role, which the plain string list
    // keyboard.layouts does not provide, so a selector would render blank.
    Item {
        id: topBar
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 32
        height: 64

        Column {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Text {
                id: clockLabel
                color: afoWhite
                font.family: "Inter"
                font.pixelSize: 34
                font.weight: Font.Bold
            }
            Text {
                id: dateLabel
                color: afoMuted
                font.family: "Inter"
                font.pixelSize: 15
            }
        }

    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            clockLabel.text = Qt.formatTime(new Date(), "hh:mm")
            dateLabel.text = Qt.formatDate(new Date(), "dddd, d MMMM yyyy")
        }
    }

    // --- Center login card ---
    Rectangle {
        id: loginCard
        anchors.centerIn: parent
        // Shifted left so the card does not cover the wallpaper's
        // shield emblem on the right.
        anchors.horizontalCenterOffset: -parent.width * 0.14
        width: 460
        height: loginColumn.height + 64
        radius: 16
        color: "#E30B1E3A"
        border.color: afoBorder
        border.width: 1

        Column {
            id: loginColumn
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 32
            width: parent.width - 64
            spacing: 14

            Image {
                id: emblem
                anchors.horizontalCenter: parent.horizontalCenter
                width: 108
                height: 108
                source: "afo-emblem.png"
                smooth: true
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "ALL FOR ONE"
                color: afoWhite
                font.family: "Inter"
                font.pixelSize: 30
                font.weight: Font.Black
                font.letterSpacing: 5
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 6
                Rectangle { width: 84; height: 5; color: afoRed }
                Rectangle { width: 44; height: 5; color: afoGreen }
                Rectangle { width: 26; height: 5; color: afoGold }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "DEBIAN \u00B7 KDE PLASMA"
                color: afoMuted
                font.family: "Inter"
                font.pixelSize: 12
                font.weight: Font.Bold
                font.letterSpacing: 6
            }

            // User picker (shown when more than one user exists)
            ListView {
                id: userList
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                height: 92
                orientation: ListView.Horizontal
                spacing: 12
                visible: userModel.count > 1
                model: userModel
                currentIndex: root.selectedUserIndex
                delegate: Item {
                    width: 84
                    height: 92
                    Column {
                        anchors.centerIn: parent
                        spacing: 6
                        Rectangle {
                            id: avatarFrame
                            width: 56
                            height: 56
                            radius: 28
                            anchors.horizontalCenter: parent.horizontalCenter
                            color: afoNavyLight
                            border.color: index === root.selectedUserIndex ? afoGold : afoBorder
                            border.width: index === root.selectedUserIndex ? 3 : 1
                            Text {
                                anchors.centerIn: parent
                                text: model.realName ? model.realName.charAt(0).toUpperCase() : "?"
                                color: afoWhite
                                font.pixelSize: 24
                                font.weight: Font.Bold
                            }
                            Image {
                                anchors.fill: parent
                                source: model.icon ? model.icon : ""
                                fillMode: Image.PreserveAspectCrop
                                smooth: true
                                visible: model.icon !== ""
                            }
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 84
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: model.realName ? model.realName : model.name
                            color: index === root.selectedUserIndex ? afoWhite : afoMuted
                            font.pixelSize: 12
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: selectUser(index, model.name)
                    }
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: textConstants.userName
                color: afoMuted
                font.pixelSize: 12
                font.weight: Font.Bold
            }

            TextBox {
                id: nameField
                width: parent.width
                height: 44
                text: userModel.lastUser
                font.pixelSize: 15
                color: afoNavyLight
                borderColor: afoBorder
                focusColor: afoRed
                hoverColor: afoNavyLight
                radius: 8
                textColor: afoWhite
                KeyNavigation.tab: passwordField
                Keys.onReturnPressed: passwordField.focus = true
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: textConstants.password
                color: afoMuted
                font.pixelSize: 12
                font.weight: Font.Bold
            }

            PasswordBox {
                id: passwordField
                width: parent.width
                height: 44
                font.pixelSize: 15
                color: afoNavyLight
                borderColor: afoBorder
                focusColor: afoRed
                hoverColor: afoNavyLight
                radius: 8
                textColor: afoWhite
                focus: true
                KeyNavigation.tab: sessionBox
                Keys.onReturnPressed: root.doLogin()
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: textConstants.session
                color: afoMuted
                font.pixelSize: 12
                font.weight: Font.Bold
                visible: sessionBox.visible
            }

            ComboBox {
                id: sessionBox
                width: parent.width
                height: 40
                visible: sessionModel.count > 1
                model: sessionModel
                index: sessionModel.lastIndex
                color: afoNavyLight
                borderColor: afoBorder
                focusColor: afoRed
                hoverColor: afoNavyLight
                menuColor: afoNavy
                textColor: afoWhite
                font.pixelSize: 14
                KeyNavigation.tab: loginButton
            }

            Text {
                id: errorLabel
                anchors.horizontalCenter: parent.horizontalCenter
                color: afoRed
                font.pixelSize: 13
                font.weight: Font.Bold
                visible: text !== ""
            }

            // Login button (custom, so the hero-red styling is exact)
            Rectangle {
                id: loginButton
                width: parent.width
                height: 46
                radius: 10
                color: loginMouse.containsMouse ? "#D62828" : afoRed
                Text {
                    anchors.centerIn: parent
                    text: textConstants.login
                    color: afoWhite
                    font.pixelSize: 16
                    font.weight: Font.Bold
                }
                MouseArea {
                    id: loginMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.doLogin()
                }
                Keys.onReturnPressed: root.doLogin()
            }
        }
    }

    // --- Bottom bar: power controls ---
    Row {
        id: bottomBar
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        anchors.margins: 32
        spacing: 12

        Repeater {
            model: [
                { "label": textConstants.suspend, "action": function() { sddm.suspend() }, "show": sddm.canSuspend },
                { "label": textConstants.reboot, "action": function() { sddm.reboot() }, "show": sddm.canReboot },
                { "label": textConstants.shutdown, "action": function() { sddm.powerOff() }, "show": sddm.canPowerOff }
            ]
            delegate: Rectangle {
                width: powerLabel.width + 32
                height: 40
                radius: 20
                color: powerMouse.containsMouse ? afoNavyLight : "#B30B1E3A"
                border.color: afoBorder
                border.width: 1
                visible: modelData.show
                Text {
                    id: powerLabel
                    anchors.centerIn: parent
                    text: modelData.label
                    color: afoWhite
                    font.pixelSize: 14
                    font.weight: Font.Bold
                }
                MouseArea {
                    id: powerMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: modelData.action()
                }
            }
        }
    }

    Component.onCompleted: {
        clockLabel.text = Qt.formatTime(new Date(), "hh:mm")
        dateLabel.text = Qt.formatDate(new Date(), "dddd, d MMMM yyyy")
        passwordField.focus = true
    }
}
