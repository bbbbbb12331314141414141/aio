// Main.qml — AFO Settings starter surface (1000x650).
//
// Uses ONLY afo-brand components (AFOHeader, AFOSidebarItem, AFOCard,
// AFOButton, AFOSectionTitle, AFOChip, AFOSearchField) and AFOTheme tokens.
// Plain QtQuick primitives are used only for controls the brand kit does
// not provide yet (accent swatches, wallpaper thumbnails).
//
// Panels:
//   Appearance — real: accent picker + AFO Dark/Light theme toggle
//     (applies AFODark/AFOLight to the whole desktop), persisted to
//     ~/.config/afo/settings.conf through the `afoBackend` C++ bridge
//     (falls back to in-memory defaults when no backend is present,
//     e.g. under qmltestrunner).
//   Wallpaper — real: lists the PNG/JPG wallpapers in
//     desktop/afo-brand/wallpapers/ (hero art + CC0 photo set),
//     records the choice in the config file, and applies it through
//     plasma-apply-wallpaperimage when that tool exists.
//   Network — real in-app controls via NetworkManager (nmcli):
//     status, devices/IP/DNS/gateway, connections, Wi-Fi scan/connect,
//     networking/Wi-Fi toggles, forget. Sound — real volume/mute via
//     pactl (PipeWire/Pulse). Plasma modules remain as advanced route.
//   About — real: runs system/afo-info/afo-info.py --json via QProcess
//     (through afoBackend) and shows name/version/arch/kernel plus the
//     "Debian maintains packages" line.
//
// The backend is optional at load time: `typeof afoBackend` guards the
// context property so the file also loads under qmltestrunner, where the
// test supplies its own mock backend object.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import AFO.Brand 1.0

ApplicationWindow {
    id: root
    width: 1000
    height: 650
    minimumWidth: 640
    minimumHeight: 480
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
    property var networkInfo: null
    property string networkError: ""
    property var soundInfo: null
    property string soundError: ""
    property var systemInfo: null
    property string systemError: ""
    readonly property var systemPanels: ["display","bluetooth","power",
        "users","datetime","accessibility","updates","security"]
    function refreshSystem() {
        root.systemInfo = null; root.systemError = "";
        if (!root.backend || typeof root.backend.systemStatus !== "function") {
            root.systemError = "Detailed settings need the updated AFO Settings backend.";
            return;
        }
        try { root.systemInfo = JSON.parse(root.backend.systemStatus(root.currentPanel)); }
        catch (e) { root.systemError = "Could not read system status."; }
    }
    function systemDo(action) {
        if (!root.backend) return;
        if (!root.backend.systemAction(root.currentPanel, action))
            root.systemError = root.backend.lastError;
        refreshSystem();
    }

    function refreshNetwork() {
        root.networkInfo = null; root.networkError = "";
        if (!root.backend || typeof root.backend.networkStatus !== "function") {
            root.networkError = "Network controls need the updated AFO Settings backend.";
            return;
        }
        try {
            var info = JSON.parse(root.backend.networkStatus());
            if (!info.available) root.networkError = info.error || "NetworkManager unavailable";
            else root.networkInfo = info;
        } catch (e) { root.networkError = "Could not read network status."; }
    }
    function networkDo(action, arg, password) {
        if (!root.backend) return;
        if (!root.backend.networkAction(action, arg || "", password || ""))
            root.networkError = root.backend.lastError;
        refreshNetwork();
    }
    function refreshSound() {
        root.soundInfo = null; root.soundError = "";
        if (!root.backend || typeof root.backend.soundStatus !== "function") {
            root.soundError = "Sound controls need the updated AFO Settings backend.";
            return;
        }
        try {
            var info = JSON.parse(root.backend.soundStatus());
            if (!info.available) root.soundError = info.error || "Audio unavailable";
            else root.soundInfo = info;
        } catch (e) { root.soundError = "Could not read sound status."; }
    }
    function soundDo(action, value) {
        if (!root.backend) return;
        if (!root.backend.soundAction(action, value))
            root.soundError = root.backend.lastError;
        refreshSound();
    }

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

    property string appearanceStatus: ""
    function setDarkMode(dark) {
        root.darkMode = dark;
        if (!root.backend)
            return;
        root.backend.setConfigValue("darkMode", dark ? "true" : "false");
        // Switch the whole desktop between the AFO Dark and AFO Light
        // themes (AFODark/AFOLight), not just this window. Guarded:
        // an older backend binary has no applyAppearance yet.
        if (typeof root.backend.applyAppearance === "function") {
            if (root.backend.applyAppearance(dark))
                root.appearanceStatus = dark
                    ? "AFO Dark theme applied to the desktop."
                    : "AFO Light theme applied to the desktop.";
            else
                root.appearanceStatus = "Saved your choice. Desktop apply is not available on this host.";
        } else {
            root.appearanceStatus = "Saved your choice. This Settings build cannot apply the desktop theme yet.";
        }
    }

    function switchPanel(key) {
        root.currentPanel = key;
        if (key === "network") refreshNetwork();
        if (key === "sound") refreshSound();
        if (root.systemPanels.indexOf(key) !== -1) refreshSystem();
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
        // Panels opened directly (--panel / initialPanel) must load too,
        // not only after a sidebar click.
        if (root.currentPanel === "network") refreshNetwork();
        if (root.currentPanel === "sound") refreshSound();
        if (root.systemPanels.indexOf(root.currentPanel) !== -1) refreshSystem();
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
        { key: "display",    label: "Display",    icon: "icon-grid.svg" },
        { key: "network",    label: "Network",    icon: "icon-list.svg" },
        { key: "bluetooth",  label: "Bluetooth",  icon: "icon-list.svg" },
        { key: "sound",      label: "Sound",      icon: "icon-star.svg" },
        { key: "power",      label: "Power",      icon: "icon-star.svg" },
        { key: "users",      label: "Users",      icon: "icon-info.svg" },
        { key: "datetime",   label: "Date, Time & Language", icon: "icon-info.svg" },
        { key: "accessibility", label: "Accessibility", icon: "icon-info.svg" },
        { key: "updates",    label: "Updates",    icon: "icon-settings.svg" },
        { key: "security",   label: "Security & Firewall", icon: "icon-settings.svg" },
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

                Flickable {
                    anchors.fill: parent
                    clip: true
                    contentWidth: width
                    contentHeight: sidebarColumn.height + AFOTheme.spacingSm * 2
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                Column {
                    id: sidebarColumn
                    x: AFOTheme.spacingSm
                    y: AFOTheme.spacingSm
                    width: sidebar.width - AFOTheme.spacingSm * 2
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
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        text: "Debian 13 · Plasma 6"
                        font.family: AFOTheme.fontFamily
                        font.pixelSize: AFOTheme.fontCaption
                        color: root.mutedTextColor
                        elide: Text.ElideRight
                    }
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
                    Flickable {
                        anchors.fill: parent
                        clip: true
                        contentWidth: width
                        contentHeight: appearanceColumn.height + AFOTheme.spacingLg * 2
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    Column {
                        id: appearanceColumn
                        x: AFOTheme.spacingLg
                        y: AFOTheme.spacingLg
                        width: parent.width - AFOTheme.spacingLg * 2
                        spacing: AFOTheme.spacingMd

                        AFOSectionTitle { width: parent.width; text: "Appearance" }

                        AFOCard {
                            width: parent.width
                            title: "Accent color"
                            content: Column {
                                width: parent.width
                                spacing: AFOTheme.spacingSm
                                Flow {
                                    width: parent.width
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
                                    width: parent.width
                                    wrapMode: Text.WordWrap
                                    text: "Saved immediately to ~/.config/afo/settings.conf"
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontCaption
                                    color: AFOTheme.textMuted
                                }
                            }
                        }

                        AFOCard {
                            width: parent.width
                            title: "Mode"
                            content: Column {
                                width: parent.width
                                spacing: AFOTheme.spacingSm
                                Flow {
                                    width: parent.width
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
                                    text: root.appearanceStatus !== "" ? root.appearanceStatus : "Dark uses the AFO Dark theme, Light the AFO Light theme — applied to the whole desktop (color scheme, panel theme and splash). Brand cards stay navy."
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
                            height: Math.max(56, accentPreviewText.implicitHeight + AFOTheme.spacingMd * 2)
                            radius: AFOTheme.radiusMd
                            color: AFOTheme.surface
                            border.width: 2
                            border.color: root.accentColor
                            Text {
                                id: accentPreviewText
                                anchors.fill: parent
                                anchors.margins: AFOTheme.spacingMd
                                text: "Accent preview — highlights use your chosen accent"
                                font.family: AFOTheme.fontFamily
                                font.pixelSize: AFOTheme.fontBody
                                color: root.accentColor
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                wrapMode: Text.WordWrap
                            }
                        }
                    }
                    }
                }

                // -- Wallpaper panel ---------------------------------------
                Item {
                    anchors.fill: parent
                    visible: root.currentPanel === "wallpaper"
                    Flickable {
                        anchors.fill: parent
                        clip: true
                        contentWidth: width
                        contentHeight: wallpaperColumn.height + AFOTheme.spacingLg * 2
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    Column {
                        id: wallpaperColumn
                        x: AFOTheme.spacingLg
                        y: AFOTheme.spacingLg
                        width: parent.width - AFOTheme.spacingLg * 2
                        spacing: AFOTheme.spacingMd

                        AFOSectionTitle { width: parent.width; text: "Wallpaper" }

                        Text {
                            visible: root.wallpapers.length === 0
                            width: parent.width
                            wrapMode: Text.WordWrap
                            text: "No wallpapers found in desktop/afo-brand/wallpapers/."
                            font.family: AFOTheme.fontFamily
                            font.pixelSize: AFOTheme.fontBody
                            color: root.contentTextColor
                        }

                        Grid {
                            width: parent.width
                            columns: Math.max(1, Math.floor((parent.width + AFOTheme.spacingMd) / (208 + AFOTheme.spacingMd)))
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
                                        width: 208
                                        spacing: AFOTheme.spacingXs
                                        Text {
                                            width: parent.width - (root.wallpaperName === modelData.name ? 76 : 0)
                                            elide: Text.ElideRight
                                            maximumLineCount: 1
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
                }

                // -- Network panel (real NetworkManager controls) -------
                Item {
                    anchors.fill: parent
                    visible: root.currentPanel === "network"
                    Flickable {
                        anchors.fill: parent
                        clip: true
                        contentWidth: width
                        contentHeight: networkColumn.height + AFOTheme.spacingLg * 2
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                        Column {
                            id: networkColumn
                            x: AFOTheme.spacingLg
                            y: AFOTheme.spacingLg
                            width: parent.width - AFOTheme.spacingLg * 2
                            spacing: AFOTheme.spacingMd
                            AFOSectionTitle { width: parent.width; text: "Network" }
                            Text {
                                text: root.networkError !== "" ? root.networkError
                                    : root.networkInfo
                                      ? ("State: " + root.networkInfo.state
                                         + " · Connectivity: " + root.networkInfo.connectivity
                                         + " · Networking: " + root.networkInfo.networking
                                         + " · Wi-Fi: " + root.networkInfo.wifi)
                                      : "Loading…"
                                color: AFOTheme.textPrimary; wrapMode: Text.WordWrap
                                width: parent.width
                                font.family: AFOTheme.fontFamily
                                font.pixelSize: AFOTheme.fontBody
                            }
                            Flow {
                                width: parent.width
                                spacing: AFOTheme.spacingSm
                                AFOButton { text: "Refresh"; onClicked: root.refreshNetwork() }
                                AFOButton {
                                    text: root.networkInfo && root.networkInfo.networking === "enabled"
                                          ? "Disable networking" : "Enable networking"
                                    onClicked: root.networkDo(
                                        root.networkInfo && root.networkInfo.networking === "enabled"
                                        ? "networking-off" : "networking-on", "", "")
                                }
                                AFOButton {
                                    text: root.networkInfo && root.networkInfo.wifi === "enabled"
                                          ? "Disable Wi-Fi" : "Enable Wi-Fi"
                                    onClicked: root.networkDo(
                                        root.networkInfo && root.networkInfo.wifi === "enabled"
                                        ? "wifi-off" : "wifi-on", "", "")
                                }
                                AFOButton { text: "Rescan Wi-Fi"
                                    onClicked: root.networkDo("rescan", "", "") }
                            }
                            AFOSectionTitle { width: parent.width; text: "Devices" }
                            Repeater {
                                model: root.networkInfo ? root.networkInfo.devices : []
                                Text {
                                    text: modelData.device + " (" + modelData.type + ") — "
                                          + modelData.state
                                          + (modelData.connection ? " · " + modelData.connection : "")
                                          + (modelData.ip4 ? "\nIP: " + modelData.ip4
                                             + " · Gateway: " + modelData.gateway
                                             + " · DNS: " + modelData.dns : "")
                                    color: AFOTheme.textPrimary; wrapMode: Text.WordWrap
                                    width: parent.width
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontBody
                                }
                            }
                            AFOSectionTitle { width: parent.width; text: "Saved connections" }
                            Repeater {
                                model: root.networkInfo ? root.networkInfo.connections : []
                                RowLayout {
                                    width: parent.width
                                    spacing: AFOTheme.spacingSm
                                    Text {
                                        Layout.fillWidth: true
                                        Layout.minimumWidth: 0
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                        text: modelData.name + " (" + modelData.type + ")"
                                              + (modelData.active ? " — active" : "")
                                        color: AFOTheme.textPrimary
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontBody
                                    }
                                    AFOButton {
                                        text: modelData.active ? "Disconnect" : "Connect"
                                        onClicked: root.networkDo(
                                            modelData.active ? "disconnect" : "connect",
                                            modelData.name, "")
                                    }
                                    AFOButton { text: "Forget"
                                        onClicked: root.networkDo("forget", modelData.name, "") }
                                }
                            }
                            AFOSectionTitle { width: parent.width; text: "Wi-Fi networks" }
                            TextField {
                                id: wifiPassword
                                placeholderText: "Wi-Fi password (if needed)"
                                echoMode: TextInput.Password
                                width: Math.min(320, parent.width)
                            }
                            Repeater {
                                model: root.networkInfo ? root.networkInfo.wifiNetworks : []
                                RowLayout {
                                    width: parent.width
                                    spacing: AFOTheme.spacingSm
                                    Text {
                                        Layout.fillWidth: true
                                        Layout.minimumWidth: 0
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                        text: (modelData.inUse ? "* " : "") + modelData.ssid
                                              + " · " + modelData.signal + "% · "
                                              + (modelData.security || "open")
                                        color: AFOTheme.textPrimary
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontBody
                                    }
                                    AFOButton { text: "Connect"
                                        onClicked: root.networkDo("wifi-connect",
                                            modelData.ssid, wifiPassword.text) }
                                }
                            }
                            AFOButton { text: "Advanced: Plasma Network Settings"
                                onClicked: root.openModule("network", networkStatus) }
                            Text { id: networkStatus; text: ""
                                width: parent.width; wrapMode: Text.WordWrap
                                color: AFOTheme.textMuted
                                font.family: AFOTheme.fontFamily
                                font.pixelSize: AFOTheme.fontBody }
                        }
                    }
                }

                // -- Sound panel (real pactl controls) ------------------
                Item {
                    anchors.fill: parent
                    visible: root.currentPanel === "sound"
                    Flickable {
                        anchors.fill: parent
                        clip: true
                        contentWidth: width
                        contentHeight: soundColumn.height + AFOTheme.spacingLg * 2
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    Column {
                        id: soundColumn
                        x: AFOTheme.spacingLg
                        y: AFOTheme.spacingLg
                        width: parent.width - AFOTheme.spacingLg * 2
                        spacing: AFOTheme.spacingMd
                        AFOSectionTitle { width: parent.width; text: "Sound" }
                        Text {
                            text: root.soundError !== "" ? root.soundError
                                : root.soundInfo
                                  ? ("Output: " + root.soundInfo.sink
                                     + " · Volume: " + root.soundInfo.volume + "%"
                                     + (root.soundInfo.muted ? " · Muted" : ""))
                                  : "Loading…"
                            color: AFOTheme.textPrimary; wrapMode: Text.WordWrap
                            width: parent.width
                            font.family: AFOTheme.fontFamily
                            font.pixelSize: AFOTheme.fontBody
                        }
                        Slider {
                            id: volumeSlider
                            from: 0; to: 150; stepSize: 1; width: Math.min(420, parent.width)
                            value: root.soundInfo ? root.soundInfo.volume : 50
                            onMoved: root.soundDo("volume", Math.round(value))
                        }
                        Flow {
                            width: parent.width
                            spacing: AFOTheme.spacingSm
                            AFOButton { text: "Refresh"; onClicked: root.refreshSound() }
                            AFOButton {
                                text: root.soundInfo && root.soundInfo.muted ? "Unmute" : "Mute"
                                onClicked: root.soundDo("mute",
                                    root.soundInfo && root.soundInfo.muted ? 0 : 1)
                            }
                        }
                        Repeater {
                            model: root.soundInfo ? root.soundInfo.sinks : []
                            Text {
                                width: parent.width; wrapMode: Text.WordWrap
                                text: modelData.name + " — " + modelData.state
                                color: AFOTheme.textPrimary
                                font.family: AFOTheme.fontFamily
                                font.pixelSize: AFOTheme.fontBody
                            }
                        }
                        AFOButton { text: "Advanced: Plasma Sound Settings"
                            onClicked: root.openModule("sound", soundStatus) }
                        Text { id: soundStatus; text: ""
                            width: parent.width; wrapMode: Text.WordWrap
                            color: AFOTheme.textMuted
                            font.family: AFOTheme.fontFamily
                            font.pixelSize: AFOTheme.fontBody }
                    }
                    }
                }


                // -- Detailed system categories (real backends) -----
                Item {
                    anchors.fill: parent
                    visible: root.systemPanels.indexOf(root.currentPanel) !== -1
                    Flickable {
                        anchors.fill: parent
                        clip: true
                        contentWidth: width
                        contentHeight: systemColumn.height + AFOTheme.spacingLg * 2
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    Column {
                        id: systemColumn
                        x: AFOTheme.spacingLg
                        y: AFOTheme.spacingLg
                        width: parent.width - AFOTheme.spacingLg * 2
                        spacing: AFOTheme.spacingMd
                        AFOSectionTitle {
                            width: parent.width
                            text: root.systemInfo ? root.systemInfo.title : "Settings"
                        }
                        Text {
                            width: parent.width; wrapMode: Text.Wrap
                            visible: root.systemError !== ""
                            text: root.systemError
                            color: root.contentTextColor
                            font.family: AFOTheme.fontFamily
                        }
                        AFOCard {
                            width: parent.width
                            showTitle: false
                            content: Column {
                                width: parent.width
                                spacing: AFOTheme.spacingXs
                                Repeater {
                                    model: root.systemInfo ? root.systemInfo.lines : []
                                    delegate: Text {
                                        width: parent.width; wrapMode: Text.Wrap
                                        text: modelData
                                        color: root.contentTextColor
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontBody
                                    }
                                }
                            }
                        }
                        Flow {
                            width: parent.width
                            spacing: AFOTheme.spacingSm
                            Repeater {
                                model: root.systemInfo ? root.systemInfo.actions : []
                                delegate: AFOButton {
                                    text: modelData.label
                                    onClicked: root.systemDo(modelData.id)
                                }
                            }
                            AFOButton {
                                text: "Refresh"
                                onClicked: root.refreshSystem()
                            }
                        }
                    }
                    }
                }

                // -- About panel -------------------------------------------
                Item {
                    anchors.fill: parent
                    visible: root.currentPanel === "about"
                    Flickable {
                        anchors.fill: parent
                        clip: true
                        contentWidth: width
                        contentHeight: aboutColumn.height + AFOTheme.spacingLg * 2
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    Column {
                        id: aboutColumn
                        x: AFOTheme.spacingLg
                        y: AFOTheme.spacingLg
                        width: parent.width - AFOTheme.spacingLg * 2
                        spacing: AFOTheme.spacingMd

                        AFOSectionTitle { width: parent.width; text: "About" }

                        AFOCard {
                            width: parent.width
                            title: "System"
                            content: Column {
                                width: parent.width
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
                                    width: parent.width
                                    spacing: AFOTheme.spacingXs
                                    Repeater {
                                        model: root.sysInfo !== null ? [
                                            { label: "Name",         value: root.sysInfo.name },
                                            { label: "Version",      value: root.sysInfo.version },
                                            { label: "Architecture", value: root.sysInfo.architecture },
                                            { label: "Kernel",       value: root.sysInfo.kernel }
                                        ] : []
                                        delegate: RowLayout {
                                            width: parent.width
                                            spacing: AFOTheme.spacingSm
                                            Text {
                                                Layout.preferredWidth: 110
                                                Layout.minimumWidth: 80
                                                elide: Text.ElideRight
                                                maximumLineCount: 1
                                                text: modelData.label
                                                font.family: AFOTheme.fontFamily
                                                font.pixelSize: AFOTheme.fontBody
                                                color: AFOTheme.textMuted
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                Layout.minimumWidth: 0
                                                wrapMode: Text.WordWrap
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
                            title: "All For One"
                            content: Column {
                                width: parent.width
                                spacing: AFOTheme.spacingXs
                                Text {
                                    width: parent.width
                                    wrapMode: Text.WordWrap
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
}
