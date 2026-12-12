// Main.qml — AFO Settings starter surface (1000x650).
//
// Uses ONLY afo-brand components (AFOHeader, AFOSidebarItem, AFOCard,
// AFOButton, AFOSectionTitle, AFOChip, AFOSearchField) and AFOTheme tokens.
// Plain QtQuick primitives are used only for controls the brand kit does
// not provide yet (accent swatches, wallpaper thumbnails).
//
// Panels:
//   Appearance — real: accent picker + dark/light mode, persisted to
//     ~/.config/afo/settings.conf through the `afoBackend` C++ bridge
//     (falls back to in-memory defaults when no backend is present,
//     e.g. under qmltestrunner).
//   Wallpaper — real: lists the PNGs in desktop/afo-brand/wallpapers/,
//     records the choice in the config file, and applies it through
//     plasma-apply-wallpaperimage when that tool exists.
//   Network / Sound — planned in-app controls; the buttons open the real
//     Plasma System Settings module (kcmshell6) where available.
//   About — real: runs system/afo-info/afo-info.py --json via QProcess
//     (through afoBackend) and shows name/version/arch/kernel plus the
//     "Debian maintains packages" line.
//
// The backend is optional at load time: `typeof afoBackend` guards the
// context property so the file also loads under qmltestrunner, where the
// test supplies its own mock backend object.

import QtQuick
import QtQuick.Controls
import AFO.Brand 1.0

ApplicationWindow {
    id: root
    width: 1000
    height: 650
    visible: true
    title: "AFO Settings"
    color: root.bgColor

    // -- Backend (C++ bridge) -------------------------------------------
    // Undefined under qmltestrunner; the test assigns a mock instead.
    property var backend: (typeof afoBackend !== "undefined") ? afoBackend : null

    // -- State ------------------------------------------------------------
    property string currentPanel: (typeof initialPanel !== "undefined" && initialPanel !== "")
                                  ? initialPanel : "appearance"
    property string accentName: "heroRed"
    property string wallpaperName: ""
    property bool darkMode: true
    property var sysInfo: null
    property string aboutError: ""

    readonly property var accents: [
        { name: "heroRed", label: "Hero Red", color: "#E63946" },
        { name: "green",   label: "Green",    color: "#2ECC71" },
        { name: "gold",    label: "Gold",     color: "#FFC53D" },
        { name: "blue",    label: "Blue",     color: "#4FA8FF" }
    ]

    function accentColorFor(name) {
        for (var i = 0; i < root.accents.length; i++) {
            if (root.accents[i].name === name)
                return root.accents[i].color;
        }
        return "";
    }

    property color accentColor: {
        var c = root.accentColorFor(root.accentName);
        return c !== "" ? c : AFOTheme.heroRed;
    }

    // Light mode lightens the window, sidebar and content backgrounds.
    // Brand cards stay navy (the brand kit is dark-themed); see README.
    property color bgColor: root.darkMode ? AFOTheme.navy : AFOTheme.surfaceLight
    property color sidebarColor: root.darkMode ? AFOTheme.navyDark : "#E2E8F0"
    property color contentTextColor: root.darkMode ? AFOTheme.textPrimary : AFOTheme.textDark
    property color mutedTextColor: root.darkMode ? AFOTheme.textMuted : "#5A6B80"

    // -- Config -----------------------------------------------------------
    function loadConfig() {
        if (!root.backend)
            return;
        var accent = root.backend.configValue("accent", "heroRed");
        if (root.accentColorFor(accent) !== "")
            root.accentName = accent;
        root.darkMode = root.backend.configValue("darkMode", "true") === "true";
        root.wallpaperName = root.backend.configValue("wallpaper", "");
    }

    function setAccent(name) {
        if (root.accentColorFor(name) === "")
            return;
        root.accentName = name;
        if (root.backend)
            root.backend.setConfigValue("accent", name);
    }

    function setDarkMode(dark) {
        root.darkMode = dark;
        if (root.backend)
            root.backend.setConfigValue("darkMode", dark ? "true" : "false");
    }

    function switchPanel(key) {
        root.currentPanel = key;
    }

    // -- Wallpaper --------------------------------------------------------
    // Plain JS array (not ListModel): qmllint 6.4.2 cannot resolve
    // QtQml.Models types, and the runtime is authoritative here.
    property var wallpapers: []

    function refreshWallpapers() {
        root.wallpapers = [];
        if (!root.backend)
            return;
        root.wallpapers = root.backend.listWallpapers();
    }

    function selectWallpaper(name, fileUrl) {
        root.wallpaperName = name;
        if (!root.backend) {
            wallpaperStatus.text = "Saved in memory only (settings backend unavailable).";
            return;
        }
        root.backend.setConfigValue("wallpaper", name);
        if (root.backend.applyWallpaper(fileUrl))
            wallpaperStatus.text = "Applied to the Plasma desktop and saved as your choice.";
        else
            wallpaperStatus.text = "Saved as your choice. Desktop apply is not available on this host (plasma-apply-wallpaperimage not found).";
    }

    // -- About ------------------------------------------------------------
    function refreshAbout() {
        root.sysInfo = null;
        if (!root.backend) {
            root.aboutError = "System information is unavailable: the settings backend is not running.";
            return;
        }
        if (!root.backend.afoInfoAvailable) {
            root.aboutError = "afo-info was not found next to this app (system/afo-info/afo-info.py).";
            return;
        }
        var raw = root.backend.runAfoInfo();
        if (!raw) {
            root.aboutError = "Could not run afo-info. Check that python3 and system/afo-info/afo-info.py are present.";
            return;
        }
        try {
            root.sysInfo = JSON.parse(raw);
            root.aboutError = "";
        } catch (e) {
            root.aboutError = "Could not parse the afo-info output.";
        }
    }

    // -- System settings (Network / Sound) --------------------------------
    function openModule(module, statusItem) {
        if (!root.backend) {
            statusItem.text = "Plasma System Settings is not available: the settings backend is not running.";
            return;
        }
        if (root.backend.openSystemSettings(module))
            statusItem.text = "Opened in Plasma System Settings.";
        else
            statusItem.text = "Plasma System Settings is not available on this host (no kcmshell6 or systemsettings found).";
    }

    Component.onCompleted: {
        loadConfig();
        refreshWallpapers();
        refreshAbout();
        if (root.backend && root.backend.autotest) {
            // Verification hook: AFO_SETTINGS_AUTOTEST=1 exercises the
            // config write/read round-trip and the About panel, logs the
            // result, then quits. See README.md.
            root.setAccent("gold");
            var persistedAccent = root.backend.configValue("accent", "");
            var persistedWallpaper = "";
            if (root.wallpapers.length > 0) {
                var first = root.wallpapers[0];
                root.selectWallpaper(first.name, first.url);
                persistedWallpaper = root.backend.configValue("wallpaper", "");
            }
            root.refreshAbout();
            console.log("AFO-SELFTEST accent=" + root.accentName
                        + " persistedAccent=" + persistedAccent
                        + " wallpaper=" + persistedWallpaper
                        + " aboutName=" + (root.sysInfo ? root.sysInfo.name : "none")
                        + " aboutArch=" + (root.sysInfo ? root.sysInfo.architecture : "none"));
            Qt.quit();
        }
    }

    // Sidebar categories (plain array: see wallpaper note above).
    readonly property var categories: [
        { key: "appearance", label: "Appearance", icon: "icon-settings.svg" },
        { key: "wallpaper",  label: "Wallpaper",  icon: "icon-grid.svg" },
        { key: "network",    label: "Network",    icon: "icon-list.svg" },
        { key: "sound",      label: "Sound",      icon: "icon-star.svg" },
        { key: "about",      label: "About",      icon: "icon-info.svg" }
    ]

    // -- Layout -----------------------------------------------------------
    Column {
        anchors.fill: parent

        AFOHeader {
            width: parent.width
            title: "AFO Settings"
            subtitle: "All For One — System Settings"
            showSearch: true
            searchContent: AFOSearchField {
                id: searchField
                anchors.fill: parent
                placeholderText: "Filter categories…"
            }
        }

        Row {
            width: parent.width
            height: parent.height - AFOTheme.headerHeight

            // Sidebar
            Rectangle {
                id: sidebar
                width: AFOTheme.sidebarWidth
                height: parent.height
                color: root.sidebarColor

                Column {
                    anchors.fill: parent
                    anchors.margins: AFOTheme.spacingSm
                    spacing: AFOTheme.spacingXs

                    Repeater {
                        model: root.categories
                        delegate: AFOSidebarItem {
                            width: parent.width
                            text: modelData.label
                            iconSource: Qt.resolvedUrl("../afo-brand/assets/" + modelData.icon)
                            selected: root.currentPanel === modelData.key
                            visible: searchField.text === ""
                                     || modelData.label.toLowerCase().indexOf(searchField.text.toLowerCase()) !== -1
                            onClicked: root.switchPanel(modelData.key)
                        }
                    }

                    Item { width: 1; height: AFOTheme.spacingMd }

                    Text {
                        width: parent.width
                        text: "AFO Settings 0.1"
                        font.family: AFOTheme.fontFamily
                        font.pixelSize: AFOTheme.fontCaption
                        color: root.mutedTextColor
                    }
                    Text {
                        width: parent.width
                        text: "Debian 13 · Plasma 6"
                        font.family: AFOTheme.fontFamily
                        font.pixelSize: AFOTheme.fontCaption
                        color: root.mutedTextColor
                    }
                }
            }

            // Content area
            Item {
                width: parent.width - AFOTheme.sidebarWidth
                height: parent.height

                // -- Appearance panel --------------------------------------
                Item {
                    anchors.fill: parent
                    visible: root.currentPanel === "appearance"

                    Column {
                        anchors.fill: parent
                        anchors.margins: AFOTheme.spacingLg
                        spacing: AFOTheme.spacingMd

                        AFOSectionTitle { text: "Appearance" }

                        AFOCard {
                            width: parent.width
                            height: 132
                            title: "Accent color"
                            content: Column {
                                anchors.fill: parent
                                spacing: AFOTheme.spacingSm
                                Row {
                                    spacing: AFOTheme.spacingSm
                                    Repeater {
                                        model: root.accents
                                        delegate: Rectangle {
                                            width: 44
                                            height: 44
                                            radius: AFOTheme.radiusMd
                                            color: modelData.color
                                            border.width: root.accentName === modelData.name ? 3 : 1
                                            border.color: root.accentName === modelData.name
                                                          ? AFOTheme.textPrimary : AFOTheme.navyBorder
                                            Text {
                                                anchors.centerIn: parent
                                                visible: root.accentName === modelData.name
                                                text: "✓"
                                                font.pixelSize: 20
                                                font.bold: true
                                                color: modelData.name === "gold" ? AFOTheme.textDark : AFOTheme.textPrimary
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                onClicked: root.setAccent(modelData.name)
                                            }
                                        }
                                    }
                                }
                                Text {
                                    text: "Saved immediately to ~/.config/afo/settings.conf"
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontCaption
                                    color: AFOTheme.textMuted
                                }
                            }
                        }

                        AFOCard {
                            width: parent.width
                            height: 132
                            title: "Mode"
                            content: Column {
                                anchors.fill: parent
                                spacing: AFOTheme.spacingSm
                                Row {
                                    spacing: AFOTheme.spacingSm
                                    AFOButton {
                                        text: "Dark"
                                        variant: root.darkMode ? "primary" : "secondary"
                                        onClicked: root.setDarkMode(true)
                                    }
                                    AFOButton {
                                        text: "Light"
                                        variant: !root.darkMode ? "primary" : "secondary"
                                        onClicked: root.setDarkMode(false)
                                    }
                                }
                                Text {
                                    text: "Light mode lightens the window and sidebar. Brand cards stay navy — the brand kit is dark-themed (see README)."
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontCaption
                                    color: AFOTheme.textMuted
                                    wrapMode: Text.WordWrap
                                    width: parent.width
                                }
                            }
                        }

                        // Accent preview strip (uses the chosen accent for real)
                        Rectangle {
                            width: parent.width
                            height: 56
                            radius: AFOTheme.radiusMd
                            color: AFOTheme.surface
                            border.width: 2
                            border.color: root.accentColor
                            Text {
                                anchors.centerIn: parent
                                text: "Accent preview — highlights use your chosen accent"
                                font.family: AFOTheme.fontFamily
                                font.pixelSize: AFOTheme.fontBody
                                color: root.accentColor
                            }
                        }
                    }
                }

                // -- Wallpaper panel ---------------------------------------
                Item {
                    anchors.fill: parent
                    visible: root.currentPanel === "wallpaper"

                    Column {
                        anchors.fill: parent
                        anchors.margins: AFOTheme.spacingLg
                        spacing: AFOTheme.spacingMd

                        AFOSectionTitle { text: "Wallpaper" }

                        Text {
                            visible: root.wallpapers.length === 0
                            text: "No wallpapers found in desktop/afo-brand/wallpapers/."
                            font.family: AFOTheme.fontFamily
                            font.pixelSize: AFOTheme.fontBody
                            color: root.contentTextColor
                        }

                        Grid {
                            columns: 3
                            spacing: AFOTheme.spacingMd
                            Repeater {
                                model: root.wallpapers
                                delegate: Column {
                                    spacing: AFOTheme.spacingXs
                                    Rectangle {
                                        width: 208
                                        height: 117
                                        radius: AFOTheme.radiusMd
                                        color: AFOTheme.navyDark
                                        border.width: root.wallpaperName === modelData.name ? 3 : 1
                                        border.color: root.wallpaperName === modelData.name
                                                      ? AFOTheme.gold : AFOTheme.navyBorder
                                        clip: true
                                        Image {
                                            anchors.fill: parent
                                            source: modelData.url
                                            fillMode: Image.PreserveAspectCrop
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: root.selectWallpaper(modelData.name, modelData.url)
                                        }
                                    }
                                    Row {
                                        spacing: AFOTheme.spacingXs
                                        Text {
                                            text: modelData.name
                                            font.family: AFOTheme.fontFamily
                                            font.pixelSize: AFOTheme.fontCaption
                                            color: root.contentTextColor
                                        }
                                        AFOChip {
                                            visible: root.wallpaperName === modelData.name
                                            text: "Current"
                                            gold: true
                                        }
                                    }
                                }
                            }
                        }

                        Text {
                            id: wallpaperStatus
                            text: root.wallpaperName === ""
                                  ? "Pick a wallpaper to record it as your AFO choice."
                                  : "Current choice: " + root.wallpaperName
                            font.family: AFOTheme.fontFamily
                            font.pixelSize: AFOTheme.fontBody
                            color: root.mutedTextColor
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }
                    }
                }

                // -- Network panel (planned in-app controls) ---------------
                Item {
                    anchors.fill: parent
                    visible: root.currentPanel === "network"

                    Column {
                        anchors.fill: parent
                        anchors.margins: AFOTheme.spacingLg
                        spacing: AFOTheme.spacingMd

                        AFOSectionTitle { text: "Network" }

                        AFOCard {
                            width: parent.width
                            height: 190
                            title: "Network settings"
                            content: Column {
                                anchors.fill: parent
                                spacing: AFOTheme.spacingSm
                                Text {
                                    text: "In-app network controls are planned. For now, network settings live in Plasma System Settings."
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontBody
                                    color: AFOTheme.textPrimary
                                    wrapMode: Text.WordWrap
                                    width: parent.width
                                }
                                AFOChip { text: "Planned"; highlighted: false }
                                AFOButton {
                                    text: "Open Network Settings"
                                    onClicked: root.openModule("network", networkStatus)
                                }
                                Text {
                                    id: networkStatus
                                    text: ""
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontBody
                                    color: AFOTheme.textMuted
                                    wrapMode: Text.WordWrap
                                    width: parent.width
                                }
                            }
                        }
                    }
                }

                // -- Sound panel (planned in-app controls) -----------------
                Item {
                    anchors.fill: parent
                    visible: root.currentPanel === "sound"

                    Column {
                        anchors.fill: parent
                        anchors.margins: AFOTheme.spacingLg
                        spacing: AFOTheme.spacingMd

                        AFOSectionTitle { text: "Sound" }

                        AFOCard {
                            width: parent.width
                            height: 190
                            title: "Sound settings"
                            content: Column {
                                anchors.fill: parent
                                spacing: AFOTheme.spacingSm
                                Text {
                                    text: "In-app sound controls are planned. For now, sound settings live in Plasma System Settings."
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontBody
                                    color: AFOTheme.textPrimary
                                    wrapMode: Text.WordWrap
                                    width: parent.width
                                }
                                AFOChip { text: "Planned"; highlighted: false }
                                AFOButton {
                                    text: "Open Sound Settings"
                                    onClicked: root.openModule("sound", soundStatus)
                                }
                                Text {
                                    id: soundStatus
                                    text: ""
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontBody
                                    color: AFOTheme.textMuted
                                    wrapMode: Text.WordWrap
                                    width: parent.width
                                }
                            }
                        }
                    }
                }

                // -- About panel -------------------------------------------
                Item {
                    anchors.fill: parent
                    visible: root.currentPanel === "about"

                    Column {
                        anchors.fill: parent
                        anchors.margins: AFOTheme.spacingLg
                        spacing: AFOTheme.spacingMd

                        AFOSectionTitle { text: "About" }

                        AFOCard {
                            width: parent.width
                            height: 250
                            title: "System"
                            content: Column {
                                anchors.fill: parent
                                spacing: AFOTheme.spacingSm

                                Text {
                                    visible: root.aboutError !== ""
                                    text: root.aboutError
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontBody
                                    color: AFOTheme.warning
                                    wrapMode: Text.WordWrap
                                    width: parent.width
                                }

                                Column {
                                    visible: root.sysInfo !== null
                                    spacing: AFOTheme.spacingXs
                                    Repeater {
                                        model: root.sysInfo !== null ? [
                                            { label: "Name",         value: root.sysInfo.name },
                                            { label: "Version",      value: root.sysInfo.version },
                                            { label: "Architecture", value: root.sysInfo.architecture },
                                            { label: "Kernel",       value: root.sysInfo.kernel }
                                        ] : []
                                        delegate: Row {
                                            spacing: AFOTheme.spacingSm
                                            Text {
                                                width: 110
                                                text: modelData.label
                                                font.family: AFOTheme.fontFamily
                                                font.pixelSize: AFOTheme.fontBody
                                                color: AFOTheme.textMuted
                                            }
                                            Text {
                                                text: modelData.value !== undefined ? modelData.value : ""
                                                font.family: AFOTheme.fontFamily
                                                font.pixelSize: AFOTheme.fontBody
                                                font.bold: true
                                                color: AFOTheme.textPrimary
                                            }
                                        }
                                    }
                                    Text {
                                        text: root.sysInfo !== null && root.sysInfo.package_maintenance
                                              ? root.sysInfo.package_maintenance
                                              : "Debian maintains system, desktop, and application packages."
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontBody
                                        color: AFOTheme.accentGreen
                                        wrapMode: Text.WordWrap
                                        width: parent.width
                                    }
                                }

                                AFOButton {
                                    text: "Refresh"
                                    variant: "secondary"
                                    small: true
                                    onClicked: root.refreshAbout()
                                }
                            }
                        }

                        AFOCard {
                            width: parent.width
                            height: 110
                            title: "All For One"
                            content: Column {
                                anchors.fill: parent
                                spacing: AFOTheme.spacingXs
                                Text {
                                    text: "AFO Settings 0.1 — starter surface."
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontBody
                                    color: AFOTheme.textPrimary
                                }
                                Text {
                                    text: "Built on Debian 13 (Trixie) with KDE Plasma 6. Debian maintains system, desktop, and application packages; AFO ships only original components and configuration."
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontBody
                                    color: AFOTheme.textMuted
                                    wrapMode: Text.WordWrap
                                    width: parent.width
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
