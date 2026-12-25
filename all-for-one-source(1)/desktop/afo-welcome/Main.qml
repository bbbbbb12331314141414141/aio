// Main.qml — AFO Welcome Center.
//
// First-run window for All For One: hero banner, quick actions, feature
// cards, system information, and a "Don't show again" preference.
// Uses only afo-brand components (AFO.Brand 1.0) plus QtQuick Controls.
// Real work (launching programs, reading system info, persistence) goes
// through the AfoBridge object provided by the afo-welcome launcher
// (launcher/main.cpp). When run without the launcher (e.g. under
// qmltestrunner) the bridge is absent and every action degrades to an
// honest on-screen note instead of pretending to work.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import AFO.Brand 1.0

Window {
    id: root
    width: 1100
    height: 700
    minimumWidth: 960
    minimumHeight: 620
    visible: true
    title: qsTr("Welcome to All For One")
    color: AFOTheme.navyDark

    // True when the C++ launcher exposed AfoBridge; false under
    // qmltestrunner or any plain QML viewer.
    readonly property bool bridgeAvailable: typeof AfoBridge !== "undefined"
    property string statusMessage: ""
    // Install action only in the live session (Adrian, 2026-12-24:
    // installed first boot must not show "Install All For One").
    // Live detection: kernel cmdline carries boot=live (live-boot),
    // and Calamares config is present only in the live image
    // (target cleanup removes /etc/calamares on install). Without
    // the bridge (QML preview) the button stays hidden too.
    readonly property bool liveSession: {
        if (!root.bridgeAvailable)
            return false
        var cmdline = AfoBridge.readTextFile("/proc/cmdline")
        return cmdline.indexOf("boot=live") !== -1
    }
    property bool infoVisible: false
    property var infoRows: []

    function brandIcon(name) {
        return root.bridgeAvailable
            ? AfoBridge.brandAsset(name)
            : "../afo-brand/assets/" + name
    }

    function note(message) {
        root.statusMessage = message
    }

    function exploreDesktop() {
        Qt.quit()
    }

    function installAFO() {
        if (!root.bridgeAvailable) {
            note("The installer can only be started from the AFO launcher, not from a plain QML preview.")
            return
        }
        // Calamares needs root (it partitions and writes the target
        // system), so launch it through pkexec — the same route as
        // the stock calamares desktop entry (Exec=pkexec calamares).
        // Plain `calamares` as the live user can never install. In
        // the live session live-config grants the live user
        // passwordless polkit access, so no prompt appears there;
        // on an installed system the normal admin prompt applies.
        if (!AfoBridge.programExists("calamares")) {
            note("Calamares is not installed in this session, so there is nothing to install from here. The installer runs from the live image.")
        } else if (!AfoBridge.programExists("pkexec")) {
            note("pkexec is not available, so the installer cannot be started with the administrator rights it needs.")
        } else if (AfoBridge.startDetached("pkexec", ["calamares"])) {
            note("Starting the All For One installer…")
        } else {
            note("Could not start Calamares: " + AfoBridge.lastError)
        }
    }

    function showSystemInfo() {
        if (!root.bridgeAvailable) {
            note("System information needs the AFO launcher (AfoBridge is not available here).")
            return
        }
        var json = AfoBridge.afoInfoJson()
        if (!json) {
            note("Could not read system information"
                 + (AfoBridge.lastError ? ": " + AfoBridge.lastError : "."))
            return
        }
        var info = JSON.parse(json)
        root.infoRows = [
            { label: "Name",         value: info.name || "All For One" },
            { label: "Version",      value: info.version || "—" },
            { label: "Architecture", value: info.architecture || "—" },
            { label: "Kernel",       value: info.kernel || "—" },
            { label: "Packages",     value: info.package_maintenance || "—" }
        ]
        root.infoVisible = true
        root.statusMessage = ""
    }

    function openSettings() {
        if (!root.bridgeAvailable) {
            note("System Settings can only be opened from the AFO launcher.")
            return
        }
        var candidates = ["systemsettings", "systemsettings5", "kcmshell6"]
        for (var i = 0; i < candidates.length; i++) {
            if (AfoBridge.programExists(candidates[i])) {
                AfoBridge.startDetached(candidates[i], [])
                note("")
                return
            }
        }
        note("No Plasma System Settings app (systemsettings) was found on this system.")
    }

    function showHelp() {
        if (!root.bridgeAvailable) {
            note("The help document can only be opened from the AFO launcher.")
            return
        }
        var path = AfoBridge.helpPath
        if (!path) {
            note("The AFO documentation could not be found on this system.")
            return
        }
        var text = AfoBridge.readTextFile(path)
        if (!text) {
            note("Could not read the help document"
                 + (AfoBridge.lastError ? ": " + AfoBridge.lastError : "."))
            return
        }
        helpText.text = text
        helpDialog.open()
    }

    ScrollView {
        id: scroller
        anchors.fill: parent
        clip: true

        Column {
            id: content
            width: root.width
            spacing: 0

            AFOHeader {
                width: parent.width
                title: qsTr("Welcome to All For One")
                subtitle: qsTr("All For One 0.1  ·  Debian 13 “Trixie”  ·  KDE Plasma 6")
                showSearch: false
            }

            // -- Hero banner -------------------------------------------------
            Rectangle {
                id: hero
                width: parent.width
                height: 196
                color: AFOTheme.navy

                gradient: Gradient {
                    GradientStop { position: 0.0; color: AFOTheme.navyLight }
                    GradientStop { position: 1.0; color: AFOTheme.navy }
                }

                // Diagonal hero-academy accents, clipped to the banner.
                Item {
                    anchors.fill: parent
                    clip: true

                    Rectangle {
                        width: 560; height: 26
                        x: 640; y: 150
                        rotation: -24
                        color: AFOTheme.heroRed
                        opacity: 0.45
                    }
                    Rectangle {
                        width: 560; height: 14
                        x: 700; y: 185
                        rotation: -24
                        color: AFOTheme.gold
                        opacity: 0.5
                    }
                    Rectangle {
                        width: 560; height: 10
                        x: 660; y: 118
                        rotation: -24
                        color: AFOTheme.accentGreen
                        opacity: 0.4
                    }

                    // Starburst accent, top right.
                    Image {
                        source: root.brandIcon("icon-star.svg")
                        sourceSize.width: 34; sourceSize.height: 34
                        x: 960; y: 18; rotation: 12; opacity: 0.9
                    }
                    Image {
                        source: root.brandIcon("icon-star.svg")
                        sourceSize.width: 22; sourceSize.height: 22
                        x: 1010; y: 62; rotation: -18; opacity: 0.7
                    }
                    Image {
                        source: root.brandIcon("icon-star.svg")
                        sourceSize.width: 16; sourceSize.height: 16
                        x: 922; y: 66; rotation: 30; opacity: 0.6
                    }
                    Image {
                        source: root.brandIcon("icon-star.svg")
                        sourceSize.width: 12; sourceSize.height: 12
                        x: 990; y: 108; rotation: 45; opacity: 0.5
                    }

                    // Large emblem watermark, right side.
                    Image {
                        source: root.brandIcon("afo-emblem.svg")
                        sourceSize.width: 260; sourceSize.height: 260
                        x: 800; y: -26
                        opacity: 0.10
                    }
                }

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: AFOTheme.spacingXl
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: AFOTheme.spacingLg

                    Image {
                        source: root.brandIcon("afo-emblem.svg")
                        sourceSize.width: 96; sourceSize.height: 96
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Column {
                        spacing: AFOTheme.spacingXs
                        anchors.verticalCenter: parent.verticalCenter

                        Image {
                            source: root.brandIcon("afo-wordmark.svg")
                            sourceSize.width: 300; sourceSize.height: 60
                        }

                        Text {
                            text: qsTr("Your hero journey starts here.")
                            font.family: AFOTheme.fontFamilyDisplay
                            font.pixelSize: 22
                            font.bold: true
                            color: AFOTheme.textPrimary
                        }

                        Text {
                            text: qsTr("A Debian-powered desktop with KDE Plasma 6 — ready for work, play, and everything in between.")
                            font.family: AFOTheme.fontFamily
                            font.pixelSize: AFOTheme.fontBody
                            color: AFOTheme.textMuted
                            wrapMode: Text.WordWrap
                            width: 560
                        }

                        Row {
                            spacing: AFOTheme.spacingXs
                            AFOChip { text: qsTr("Debian 13 “Trixie”") }
                            AFOChip { gold: true; text: qsTr("KDE Plasma 6") }
                            AFOChip { text: qsTr("AMD64 · ARM64") }
                        }
                    }
                }
            }

            // -- Quick actions ----------------------------------------------
            Column {
                width: parent.width
                anchors.left: parent.left
                anchors.leftMargin: AFOTheme.spacingXl
                anchors.right: parent.right
                anchors.rightMargin: AFOTheme.spacingXl
                spacing: AFOTheme.spacingSm

                AFOSectionTitle { text: qsTr("Get started") }

                RowLayout {
                    width: parent.width
                    spacing: AFOTheme.spacingSm

                    AFOButton {
                        objectName: "exploreButton"
                        text: qsTr("Explore the desktop")
                        Layout.fillWidth: true
                        onClicked: root.exploreDesktop()
                    }
                    AFOButton {
                        objectName: "installButton"
                        visible: root.liveSession
                        variant: "secondary"
                        text: qsTr("Install All For One")
                        Layout.fillWidth: true
                        onClicked: root.installAFO()
                    }
                    AFOButton {
                        objectName: "infoButton"
                        variant: "secondary"
                        text: qsTr("System info")
                        Layout.fillWidth: true
                        onClicked: root.showSystemInfo()
                    }
                    AFOButton {
                        objectName: "settingsButton"
                        variant: "secondary"
                        text: qsTr("Settings")
                        Layout.fillWidth: true
                        onClicked: root.openSettings()
                    }
                    AFOButton {
                        objectName: "helpButton"
                        variant: "ghost"
                        text: qsTr("Help")
                        Layout.fillWidth: true
                        onClicked: root.showHelp()
                    }
                }

                AFOSectionTitle { text: qsTr("Why All For One") }

                GridLayout {
                    width: parent.width
                    columns: 4
                    columnSpacing: AFOTheme.spacingMd
                    rowSpacing: AFOTheme.spacingMd

                    Repeater {
                        model: [
                            {
                                icon: "icon-download.svg",
                                title: qsTr("Debian-maintained updates"),
                                body: qsTr("The system, desktop, and apps are packaged and security-updated by Debian. AFO adds only its own identity and apps — nothing is forked or replaced.")
                            },
                            {
                                icon: "icon-store.svg",
                                title: qsTr("Steam ready on AMD64"),
                                body: qsTr("Steam installs automatically on AMD64 through Debian’s steam-installer, with its 32-bit libraries. ARM64 has no native Debian Steam client yet.")
                            },
                            {
                                icon: "icon-grid.svg",
                                title: qsTr("KDE Plasma 6"),
                                body: qsTr("A modern, familiar desktop on Wayland, with AFO’s own theme, panel, and launcher built on top.")
                            },
                            {
                                icon: "icon-star.svg",
                                title: qsTr("AFO-original apps"),
                                body: qsTr("The Welcome Center, launcher, and system tools are original AFO work — built here, not borrowed from elsewhere.")
                            }
                        ]

                        AFOCard {
                            objectName: "featureCard"
                            Layout.fillWidth: true
                            Layout.preferredHeight: 190
                            showTitle: false
                            content: Column {
                                anchors.fill: parent
                                spacing: AFOTheme.spacingXs

                                Image {
                                    source: root.brandIcon(modelData.icon)
                                    sourceSize.width: AFOTheme.iconSizeLarge
                                    sourceSize.height: AFOTheme.iconSizeLarge
                                }
                                Text {
                                    text: modelData.title
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontSubtitle
                                    font.bold: true
                                    color: AFOTheme.textPrimary
                                    wrapMode: Text.WordWrap
                                    width: parent.width
                                }
                                Text {
                                    text: modelData.body
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontCaption
                                    color: AFOTheme.textMuted
                                    wrapMode: Text.WordWrap
                                    width: parent.width
                                }
                            }
                        }
                    }
                }

                // -- System information (shown on demand) -------------------
                AFOCard {
                    id: infoCard
                    objectName: "infoCard"
                    visible: root.infoVisible
                    width: parent.width
                    height: 196
                    title: qsTr("System information")
                    content: Column {
                        anchors.fill: parent
                        spacing: 4

                        Repeater {
                            model: root.infoRows
                            Row {
                                // Explicit width: the value Text derives its
                                // width from this Row, so the Row must not
                                // size itself from its children (binding loop).
                                width: parent.width
                                spacing: AFOTheme.spacingSm
                                Text {
                                    text: modelData.label + ":"
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontBody
                                    font.bold: true
                                    color: AFOTheme.textMuted
                                    width: 120
                                }
                                Text {
                                    text: modelData.value
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontBody
                                    color: AFOTheme.textPrimary
                                    wrapMode: Text.WordWrap
                                    width: parent.width - 130
                                }
                            }
                        }
                    }
                }

                Text {
                    id: statusNote
                    objectName: "statusNote"
                    visible: root.statusMessage !== ""
                    text: root.statusMessage
                    font.family: AFOTheme.fontFamily
                    font.pixelSize: AFOTheme.fontBody
                    color: AFOTheme.gold
                    wrapMode: Text.WordWrap
                    width: parent.width
                }

                // -- Bottom row ----------------------------------------------
                RowLayout {
                    width: parent.width
                    spacing: AFOTheme.spacingMd

                    CheckBox {
                        id: dontShowCheck
                        objectName: "dontShowCheck"
                        text: qsTr("Don't show this welcome again")
                        font.family: AFOTheme.fontFamily
                        font.pixelSize: AFOTheme.fontBody
                        // Initialized once from the bridge (if present) instead
                        // of a live binding: a binding to `false` would make
                        // the checkbox un-toggleable when no bridge exists,
                        // and a binding to the bridge would fight onToggled.
                        Component.onCompleted: {
                            if (root.bridgeAvailable)
                                checked = AfoBridge.dontShowAgain
                        }
                        onToggled: {
                            if (root.bridgeAvailable)
                                AfoBridge.dontShowAgain = checked
                        }

                        contentItem: Text {
                            text: dontShowCheck.text
                            font: dontShowCheck.font
                            color: AFOTheme.textMuted
                            verticalAlignment: Text.AlignVCenter
                            leftPadding: dontShowCheck.indicator.width + dontShowCheck.spacing
                        }
                        indicator: Rectangle {
                            implicitWidth: 20
                            implicitHeight: 20
                            x: dontShowCheck.leftPadding
                            y: parent.height / 2 - height / 2
                            radius: 4
                            color: dontShowCheck.checked ? AFOTheme.heroRed : AFOTheme.surface
                            border.width: 1
                            border.color: AFOTheme.navyBorder
                            Text {
                                visible: dontShowCheck.checked
                                anchors.centerIn: parent
                                text: "✓"
                                font.pixelSize: 13
                                font.bold: true
                                color: AFOTheme.textPrimary
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    AFOButton {
                        variant: "ghost"
                        text: qsTr("Close")
                        onClicked: root.exploreDesktop()
                    }
                }

                Item { width: 1; height: AFOTheme.spacingMd }
            }
        }
    }

    // -- Help dialog ---------------------------------------------------------
    Dialog {
        id: helpDialog
        width: 720
        height: 500
        anchors.centerIn: parent
        modal: true

        background: Rectangle {
            color: AFOTheme.surface
            radius: AFOTheme.radiusLg
            border.width: 1
            border.color: AFOTheme.navyBorder
        }

        contentItem: Column {
            spacing: AFOTheme.spacingSm

            Text {
                text: qsTr("About All For One")
                font.family: AFOTheme.fontFamily
                font.pixelSize: AFOTheme.fontHeading
                font.bold: true
                color: AFOTheme.textPrimary
            }

            ScrollView {
                width: parent.width
                height: 360
                clip: true

                TextArea {
                    id: helpText
                    readOnly: true
                    // Fixed width (dialog is fixed-size): lets long README
                    // lines wrap instead of sizing the view to the longest line.
                    width: 680
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                    font.family: "DejaVu Sans Mono, monospace"
                    font.pixelSize: AFOTheme.fontBody
                    color: AFOTheme.textPrimary
                    background: Rectangle { color: "transparent" }
                }
            }

            RowLayout {
                width: parent.width
                Item { Layout.fillWidth: true }
                AFOButton {
                    text: qsTr("Close")
                    onClicked: helpDialog.close()
                }
            }
        }
    }
}
