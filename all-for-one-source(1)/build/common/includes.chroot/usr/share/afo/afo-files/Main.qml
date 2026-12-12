// Main.qml — AFO Files: a functional file manager for All For One.
// QML UI on the afo-brand theme + the C++ FileModel backend (FileModel.cpp),
// which performs every real filesystem operation. Run with afo-files.sh.
//
// Usage: afo-files.sh [start-folder]   (defaults to the home folder)
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import AFO.Brand 1.0
import AFO.Files 1.0
import "FileUtils.js" as FileUtils

Window {
    id: root
    width: 1100
    height: 700
    minimumWidth: 900
    minimumHeight: 500
    visible: true
    title: qsTr("AFO Files")
    color: AFOTheme.navyDark

    property string viewMode: "list"          // "list" | "grid"
    // Selection — single source of truth is the selected item's absolute
    // path. Row numbers shift whenever the model reloads (sort / filter /
    // create / rename / delete re-sorts the rows), so storing a row index
    // plus a snapshot map let the highlight and the Details panel drift
    // apart: the old code selected Pictures (row 2), creating a folder
    // inserted a row above it, and row 2 became Music while Details still
    // showed the stale Pictures snapshot. Both derived values below are
    // re-evaluated whenever the model reloads (countChanged fires on
    // every reload) or the path changes, so highlight and Details can
    // never disagree.
    property string selectedPath: ""
    readonly property int selectedIndex: {
        var _ = fileModel.count   // re-derive after every model reload
        return fileModel.indexOfPath(root.selectedPath)
    }
    readonly property var selectedEntry: {
        var _ = fileModel.count   // re-derive after every model reload
        var i = fileModel.indexOfPath(root.selectedPath)
        return i < 0 ? null : fileModel.entryAt(i)
    }
    // Default application for the selected file, resolved live from the
    // system's real associations (mimeapps.list + installed .desktop
    // files). Null when nothing handles it — the UI says so honestly.
    // Derived from the same selectedPath as the Details panel, so the
    // app shown always belongs to the item the panel describes.
    readonly property var selectedApp: {
        var _ = fileModel.count
        if (root.selectedPath === "" || (root.selectedEntry && root.selectedEntry.isDir))
            return null
        var app = fileModel.associatedApp(root.selectedPath)
        return app && app.name ? app : null
    }
    // Candidates for the "Open With" submenu, filled when the context
    // menu opens (the list depends on the right-clicked item).
    property var openWithCandidates: []
    property string dialogMode: ""            // "" | "newFolder" | "rename" | "delete"
    property bool editingPath: false
    property bool sortOpen: false
    readonly property int crumbCount: FileUtils.breadcrumbParts(fileModel.folder).length

    FileModel {
        id: fileModel
        onFolderChanged: {
            root.selectedPath = ""
            root.editingPath = false
        }
    }

    Component.onCompleted: {
        if (Qt.application.arguments.length > 1)
            fileModel.navigate(Qt.application.arguments[1])
    }

    function select(index) {
        root.selectedPath = index >= 0 ? fileModel.entryAt(index).path : ""
    }

    // Arrow-key navigation: moves the (path-based) selection and keeps
    // the newly selected row visible. In grid view Up/Down move a full
    // row; in list view they move one row.
    function moveSelection(delta) {
        if (fileModel.count === 0)
            return
        var start = root.selectedIndex < 0 ? (delta > 0 ? -1 : 0) : root.selectedIndex
        var next = Math.max(0, Math.min(fileModel.count - 1, start + delta))
        root.select(next)
        if (root.viewMode === "list")
            listView.positionViewAtIndex(next, ListView.Contain)
        else
            gridView.positionViewAtIndex(next, GridView.Contain)
    }
    readonly property int gridColumns: Math.max(1, Math.floor(gridView.width / gridView.cellWidth))

    function openIndex(index) {
        if (index < 0)
            return
        var entry = fileModel.entryAt(index)
        fileModel.openEntry(entry.path)
    }

    function categoryColor(cat) {
        switch (cat) {
        case "image": return AFOTheme.accentGreen
        case "audio": return AFOTheme.gold
        case "video": return AFOTheme.heroRed
        case "code": return AFOTheme.info
        case "document": return AFOTheme.textPrimary
        default: return AFOTheme.textMuted
        }
    }

    function iconFor(name, isDir) {
        if (isDir)
            return brandAssets + "/icon-folder.svg"
        return ""
    }

    // -- Keyboard shortcuts (disabled while typing in a text field) ------
    // Shortcut items live at Window level; each guards on text-field focus.
    Shortcut {
        sequence: "Delete"
        enabled: !searchField.activeFocus && !pathEdit.activeFocus
                 && root.dialogMode === "" && !root.editingPath
        onActivated: if (root.selectedEntry) fileModel.trashEntry(root.selectedEntry.path)
    }
    Shortcut {
        sequence: "F2"
        enabled: !searchField.activeFocus && !pathEdit.activeFocus
                 && root.dialogMode === "" && !root.editingPath
        onActivated: if (root.selectedEntry) root.dialogMode = "rename"
    }
    Shortcut {
        sequence: "Backspace"
        enabled: !searchField.activeFocus && !pathEdit.activeFocus
                 && root.dialogMode === "" && !root.editingPath
        onActivated: fileModel.goUp()
    }
    Shortcut {
        sequence: "Ctrl+C"
        enabled: !searchField.activeFocus && !pathEdit.activeFocus
                 && root.dialogMode === "" && !root.editingPath
        onActivated: if (root.selectedEntry) fileModel.copyEntries([root.selectedEntry.path])
    }
    Shortcut {
        sequence: "Ctrl+X"
        enabled: !searchField.activeFocus && !pathEdit.activeFocus
                 && root.dialogMode === "" && !root.editingPath
        onActivated: if (root.selectedEntry) fileModel.cutEntries([root.selectedEntry.path])
    }
    Shortcut {
        sequence: "Ctrl+V"
        enabled: !searchField.activeFocus && !pathEdit.activeFocus
                 && root.dialogMode === "" && !root.editingPath
        onActivated: fileModel.pasteEntries()
    }
    Shortcut {
        sequence: "Ctrl+L"
        enabled: !searchField.activeFocus && !pathEdit.activeFocus
                 && root.dialogMode === "" && !root.editingPath
        onActivated: {
            root.editingPath = true
            pathEdit.text = fileModel.folder
            pathEdit.forceActiveFocus()
        }
    }
    Shortcut {
        sequence: "Up"
        enabled: !searchField.activeFocus && !pathEdit.activeFocus
                 && root.dialogMode === "" && !root.editingPath
        onActivated: root.moveSelection(root.viewMode === "grid" ? -root.gridColumns : -1)
    }
    Shortcut {
        sequence: "Down"
        enabled: !searchField.activeFocus && !pathEdit.activeFocus
                 && root.dialogMode === "" && !root.editingPath
        onActivated: root.moveSelection(root.viewMode === "grid" ? root.gridColumns : 1)
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        AFOHeader {
            Layout.fillWidth: true
            title: qsTr("AFO Files")
            subtitle: qsTr("All For One file manager")
            showSearch: false
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // -- Sidebar ----------------------------------------------------
            Rectangle {
                Layout.preferredWidth: AFOTheme.sidebarWidth
                Layout.fillHeight: true
                color: AFOTheme.navyDark

                Column {
                    anchors.fill: parent
                    anchors.margins: AFOTheme.spacingSm
                    spacing: AFOTheme.spacingXs

                    AFOSectionTitle { text: qsTr("Places") }

                    AFOSidebarItem {
                        width: parent.width
                        text: qsTr("Home")
                        iconSource: brandAssets + "/icon-home.svg"
                        selected: fileModel.folder === fileModel.homePath
                        onClicked: fileModel.navigate(fileModel.homePath)
                    }
                    AFOSidebarItem {
                        width: parent.width
                        text: qsTr("Documents")
                        iconSource: brandAssets + "/icon-folder.svg"
                        selected: fileModel.folder === fileModel.documentsPath
                            || fileModel.folder.startsWith(fileModel.documentsPath + "/")
                        onClicked: fileModel.navigate(fileModel.documentsPath)
                    }
                    AFOSidebarItem {
                        width: parent.width
                        text: qsTr("Downloads")
                        iconSource: brandAssets + "/icon-download.svg"
                        selected: fileModel.folder === fileModel.downloadsPath
                            || fileModel.folder.startsWith(fileModel.downloadsPath + "/")
                        onClicked: fileModel.navigate(fileModel.downloadsPath)
                    }
                    AFOSidebarItem {
                        width: parent.width
                        text: qsTr("Pictures")
                        iconSource: Qt.resolvedUrl("assets/icon-pictures.svg")
                        selected: fileModel.folder === fileModel.picturesPath
                            || fileModel.folder.startsWith(fileModel.picturesPath + "/")
                        onClicked: fileModel.navigate(fileModel.picturesPath)
                    }
                    AFOSidebarItem {
                        width: parent.width
                        text: qsTr("Music")
                        iconSource: Qt.resolvedUrl("assets/icon-music.svg")
                        selected: fileModel.folder === fileModel.musicPath
                            || fileModel.folder.startsWith(fileModel.musicPath + "/")
                        onClicked: fileModel.navigate(fileModel.musicPath)
                    }
                    AFOSidebarItem {
                        width: parent.width
                        text: qsTr("Videos")
                        iconSource: Qt.resolvedUrl("assets/icon-video.svg")
                        selected: fileModel.folder === fileModel.videosPath
                            || fileModel.folder.startsWith(fileModel.videosPath + "/")
                        onClicked: fileModel.navigate(fileModel.videosPath)
                    }

                    Item { width: 1; height: AFOTheme.spacingSm }

                    AFOSectionTitle { text: qsTr("Devices") }

                    AFOSidebarItem {
                        width: parent.width
                        text: qsTr("This Device")
                        iconSource: Qt.resolvedUrl("assets/icon-devices.svg")
                        selected: fileModel.folder === "/"
                        onClicked: fileModel.navigate("/")
                    }

                    Item { Layout.fillHeight: true; width: 1 }

                    Text {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        font.family: AFOTheme.fontFamily
                        font.pixelSize: AFOTheme.fontCaption
                        color: AFOTheme.textMuted
                        text: fileModel.clipboardCount > 0
                              ? (fileModel.clipboardIsCut ? qsTr("Cut: %1 item(s) — paste to move")
                                                          : qsTr("Copied: %1 item(s) — paste to copy"))
                                .arg(fileModel.clipboardCount)
                              : qsTr("Tip: double-click a folder to open it.")
                    }
                }

                Rectangle {
                    width: 1
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    color: AFOTheme.navyBorder
                }
            }

            // -- Main pane --------------------------------------------------
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                // Toolbar row 1: navigation + path bar
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: AFOTheme.spacingSm
                    Layout.rightMargin: AFOTheme.spacingSm
                    Layout.topMargin: AFOTheme.spacingSm
                    spacing: AFOTheme.spacingXs

                    AFOButton {
                        small: true
                        variant: "ghost"
                        text: qsTr("‹")
                        enabled: fileModel.canGoBack
                        onClicked: fileModel.goBack()
                    }
                    AFOButton {
                        small: true
                        variant: "ghost"
                        text: qsTr("›")
                        enabled: fileModel.canGoForward
                        onClicked: fileModel.goForward()
                    }
                    AFOButton {
                        small: true
                        variant: "ghost"
                        text: qsTr("Up")
                        enabled: fileModel.folder !== "/"
                        onClicked: fileModel.goUp()
                    }

                    // Path bar: breadcrumb, click to edit the full path.
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: AFOTheme.buttonHeightSmall
                        color: AFOTheme.surface
                        border.width: 1
                        border.color: root.editingPath ? AFOTheme.heroRed : AFOTheme.navyBorder
                        radius: AFOTheme.radiusMd

                        Row {
                            id: breadcrumbRow
                            visible: !root.editingPath
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: AFOTheme.spacingSm
                            anchors.rightMargin: AFOTheme.spacingSm
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: AFOTheme.spacingXxs
                            clip: true

                            Repeater {
                                model: FileUtils.breadcrumbParts(fileModel.folder)
                                delegate: Row {
                                    spacing: AFOTheme.spacingXxs
                                    Text {
                                        visible: index > 0
                                        text: "/"
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontBody
                                        color: AFOTheme.navyBorder
                                    }
                                    Text {
                                        text: index === 0 ? "/" : modelData.label
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontBody
                                        color: index === root.crumbCount - 1
                                               ? AFOTheme.textPrimary : AFOTheme.textMuted
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: fileModel.navigate(modelData.path)
                                        }
                                    }
                                }
                            }
                        }

                        TextField {
                            id: pathEdit
                            visible: root.editingPath
                            anchors.fill: parent
                            anchors.leftMargin: AFOTheme.spacingSm
                            anchors.rightMargin: AFOTheme.spacingSm
                            font.family: AFOTheme.fontFamily
                            font.pixelSize: AFOTheme.fontBody
                            color: AFOTheme.textPrimary
                            background: Item {}
                            onAccepted: {
                                fileModel.navigate(text)
                                root.editingPath = false
                            }
                            Keys.onEscapePressed: root.editingPath = false
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: !root.editingPath
                            onClicked: {
                                root.editingPath = true
                                pathEdit.text = fileModel.folder
                                pathEdit.forceActiveFocus()
                                pathEdit.selectAll()
                            }
                        }
                    }
                }

                // Toolbar row 2: view, sort, search, new folder
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: AFOTheme.spacingSm
                    Layout.rightMargin: AFOTheme.spacingSm
                    Layout.topMargin: AFOTheme.spacingXs
                    spacing: AFOTheme.spacingXs

                    AFOButton {
                        small: true
                        variant: "secondary"
                        text: root.viewMode === "list" ? qsTr("Grid view") : qsTr("List view")
                        onClicked: root.viewMode = root.viewMode === "list" ? "grid" : "list"
                    }

                    AFOButton {
                        id: sortButton
                        small: true
                        variant: "secondary"
                        text: qsTr("Sort: %1 %2").arg(
                                  fileModel.sortKey === "name" ? qsTr("Name")
                                  : fileModel.sortKey === "size" ? qsTr("Size") : qsTr("Date"))
                              .arg(fileModel.sortAscending ? "↑" : "↓")
                        onClicked: root.sortOpen = !root.sortOpen
                    }

                    AFOSearchField {
                        id: searchField
                        Layout.fillWidth: true
                        Layout.preferredHeight: AFOTheme.buttonHeightSmall
                        placeholderText: qsTr("Search this folder…")
                        onTextChanged: fileModel.filter = text
                    }

                    AFOButton {
                        small: true
                        text: qsTr("+ New Folder")
                        onClicked: root.dialogMode = "newFolder"
                    }
                }

                // List column header (list view only)
                RowLayout {
                    visible: root.viewMode === "list"
                    Layout.fillWidth: true
                    Layout.leftMargin: AFOTheme.spacingSm
                    Layout.rightMargin: AFOTheme.spacingSm
                    Layout.topMargin: AFOTheme.spacingSm
                    spacing: AFOTheme.spacingSm

                    Text {
                        Layout.preferredWidth: 220
                        font.family: AFOTheme.fontFamily
                        font.pixelSize: AFOTheme.fontCaption
                        font.bold: true
                        color: AFOTheme.textMuted
                        text: qsTr("Name") + (fileModel.sortKey === "name" ? (fileModel.sortAscending ? " ↑" : " ↓") : "")
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: { fileModel.sortKey = "name"; fileModel.sortAscending = !fileModel.sortAscending } }
                    }
                    Text {
                        Layout.preferredWidth: 80
                        font.family: AFOTheme.fontFamily
                        font.pixelSize: AFOTheme.fontCaption
                        font.bold: true
                        color: AFOTheme.textMuted
                        text: qsTr("Size") + (fileModel.sortKey === "size" ? (fileModel.sortAscending ? " ↑" : " ↓") : "")
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: { fileModel.sortKey = "size"; fileModel.sortAscending = !fileModel.sortAscending } }
                    }
                    Text {
                        Layout.preferredWidth: 120
                        font.family: AFOTheme.fontFamily
                        font.pixelSize: AFOTheme.fontCaption
                        font.bold: true
                        color: AFOTheme.textMuted
                        text: qsTr("Modified") + (fileModel.sortKey === "date" ? (fileModel.sortAscending ? " ↑" : " ↓") : "")
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: { fileModel.sortKey = "date"; fileModel.sortAscending = !fileModel.sortAscending } }
                    }
                    Text {
                        Layout.fillWidth: true
                        font.family: AFOTheme.fontFamily
                        font.pixelSize: AFOTheme.fontCaption
                        font.bold: true
                        color: AFOTheme.textMuted
                        text: qsTr("Type")
                    }
                }

                // File listing: list view / grid view over the same model.
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.leftMargin: AFOTheme.spacingSm
                    Layout.rightMargin: AFOTheme.spacingSm
                    Layout.topMargin: AFOTheme.spacingXs
                    Layout.bottomMargin: AFOTheme.spacingSm

                    ListView {
                        id: listView
                        visible: root.viewMode === "list"
                        anchors.fill: parent
                        model: fileModel
                        clip: true
                        spacing: 2
                        ScrollBar.vertical: ScrollBar {}

                        delegate: Rectangle {
                            width: listView.width
                            height: 40
                            color: root.selectedIndex === index
                                   ? AFOTheme.navyLight
                                   : (mouseArea.containsMouse ? AFOTheme.surface : "transparent")
                            radius: AFOTheme.radiusSm

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: AFOTheme.spacingXs
                                anchors.rightMargin: AFOTheme.spacingXs
                                spacing: AFOTheme.spacingSm

                                Image {
                                    visible: model.isDir
                                    source: brandAssets + "/icon-folder.svg"
                                    sourceSize.width: AFOTheme.iconSize
                                    sourceSize.height: AFOTheme.iconSize
                                    Layout.alignment: Qt.AlignVCenter
                                }
                                Rectangle {
                                    visible: !model.isDir
                                    Layout.preferredWidth: AFOTheme.iconSize
                                    Layout.preferredHeight: AFOTheme.iconSize
                                    Layout.alignment: Qt.AlignVCenter
                                    radius: 4
                                    color: AFOTheme.surface
                                    border.width: 1
                                    border.color: root.categoryColor(FileUtils.category(model.name, false))
                                    Text {
                                        anchors.centerIn: parent
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: 8
                                        font.bold: true
                                        color: root.categoryColor(FileUtils.category(model.name, false))
                                        text: {
                                            var n = model.name
                                            var dot = n.lastIndexOf(".")
                                            return dot > 0 ? n.slice(dot + 1, dot + 4).toUpperCase() : "?"
                                        }
                                    }
                                }
                                Text {
                                    Layout.preferredWidth: 220
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontBody
                                    color: AFOTheme.textPrimary
                                    elide: Text.ElideRight
                                    text: model.name
                                }
                                Text {
                                    Layout.preferredWidth: 80
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontBody
                                    color: AFOTheme.textMuted
                                    text: model.sizeText
                                }
                                Text {
                                    Layout.preferredWidth: 120
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontBody
                                    color: AFOTheme.textMuted
                                    text: model.modifiedText
                                }
                                Text {
                                    Layout.fillWidth: true
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontBody
                                    color: AFOTheme.textMuted
                                    elide: Text.ElideRight
                                    text: model.type
                                }
                            }

                            MouseArea {
                                id: mouseArea
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: (mouse) => {
                                    if (mouse.button === Qt.RightButton) {
                                        root.select(index)
                                        root.openWithCandidates = fileModel.openWithCandidates(fileModel.entryAt(index).path)
                                        root.showContextMenu(mouseArea, mouse.x, mouse.y)
                                    } else {
                                        root.select(index)
                                    }
                                }
                                onDoubleClicked: root.openIndex(index)
                            }
                        }
                    }

                    GridView {
                        id: gridView
                        visible: root.viewMode === "grid"
                        anchors.fill: parent
                        model: fileModel
                        clip: true
                        cellWidth: 132
                        cellHeight: 132
                        ScrollBar.vertical: ScrollBar {}

                        delegate: Rectangle {
                            width: 124
                            height: 124
                            color: root.selectedIndex === index
                                   ? AFOTheme.navyLight
                                   : (gridMouse.containsMouse ? AFOTheme.surface : "transparent")
                            radius: AFOTheme.radiusMd
                            border.width: root.selectedIndex === index ? 1 : 0
                            border.color: AFOTheme.heroRed

                            Column {
                                anchors.fill: parent
                                anchors.margins: AFOTheme.spacingXs
                                spacing: AFOTheme.spacingXs

                                Image {
                                    visible: model.isDir
                                    source: brandAssets + "/icon-folder.svg"
                                    sourceSize.width: 48
                                    sourceSize.height: 48
                                    anchors.horizontalCenter: parent.horizontalCenter
                                }
                                Rectangle {
                                    visible: !model.isDir
                                    width: 48
                                    height: 48
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    radius: 6
                                    color: AFOTheme.surface
                                    border.width: 1
                                    border.color: root.categoryColor(FileUtils.category(model.name, false))
                                    Text {
                                        anchors.centerIn: parent
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: 12
                                        font.bold: true
                                        color: root.categoryColor(FileUtils.category(model.name, false))
                                        text: {
                                            var n = model.name
                                            var dot = n.lastIndexOf(".")
                                            return dot > 0 ? n.slice(dot + 1, dot + 4).toUpperCase() : "?"
                                        }
                                    }
                                }
                                Text {
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontBody
                                    color: AFOTheme.textPrimary
                                    text: model.name
                                }
                                Text {
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontCaption
                                    color: AFOTheme.textMuted
                                    text: model.isDir ? qsTr("Folder") : model.sizeText
                                }
                            }

                            MouseArea {
                                id: gridMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: (mouse) => {
                                    if (mouse.button === Qt.RightButton) {
                                        root.select(index)
                                        root.openWithCandidates = fileModel.openWithCandidates(fileModel.entryAt(index).path)
                                        root.showContextMenu(gridMouse, mouse.x, mouse.y)
                                    } else {
                                        root.select(index)
                                    }
                                }
                                onDoubleClicked: root.openIndex(index)
                            }
                        }
                    }

                    Text {
                        visible: fileModel.count === 0
                        anchors.centerIn: parent
                        font.family: AFOTheme.fontFamily
                        font.pixelSize: AFOTheme.fontSubtitle
                        color: AFOTheme.textMuted
                        text: fileModel.filter !== ""
                              ? qsTr("No items match “%1”.").arg(fileModel.filter)
                              : qsTr("This folder is empty.")
                    }
                }
            }

            // -- Info panel -------------------------------------------------
            Rectangle {
                Layout.preferredWidth: 250
                Layout.fillHeight: true
                color: AFOTheme.navy
                visible: root.width >= 1000

                Rectangle {
                    width: 1
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    color: AFOTheme.navyBorder
                }

                AFOCard {
                    anchors.fill: parent
                    anchors.margins: AFOTheme.spacingSm
                    title: qsTr("Details")

                    content: Column {
                        width: parent.width
                        spacing: AFOTheme.spacingXs

                        Text {
                            width: parent.width
                            wrapMode: Text.Wrap
                            font.family: AFOTheme.fontFamily
                            font.pixelSize: AFOTheme.fontBody
                            font.bold: true
                            color: AFOTheme.textPrimary
                            text: root.selectedEntry ? root.selectedEntry.name : qsTr("No selection")
                        }
                        Text {
                            width: parent.width
                            wrapMode: Text.Wrap
                            font.family: AFOTheme.fontFamily
                            font.pixelSize: AFOTheme.fontCaption
                            color: AFOTheme.textMuted
                            text: root.selectedEntry
                                  ? qsTr("Type: %1").arg(root.selectedEntry.type)
                                  : qsTr("Select a file or folder to see details.")
                        }
                        Text {
                            visible: root.selectedEntry !== null
                            width: parent.width
                            font.family: AFOTheme.fontFamily
                            font.pixelSize: AFOTheme.fontCaption
                            color: AFOTheme.textMuted
                            text: root.selectedEntry ? qsTr("Size: %1").arg(root.selectedEntry.sizeText) : ""
                        }
                        Text {
                            visible: root.selectedEntry !== null
                            width: parent.width
                            font.family: AFOTheme.fontFamily
                            font.pixelSize: AFOTheme.fontCaption
                            color: AFOTheme.textMuted
                            text: root.selectedEntry ? qsTr("Modified: %1").arg(root.selectedEntry.modifiedText) : ""
                        }
                        Text {
                            visible: root.selectedEntry !== null
                            width: parent.width
                            wrapMode: Text.Wrap
                            font.family: AFOTheme.fontFamily
                            font.pixelSize: AFOTheme.fontCaption
                            color: AFOTheme.textMuted
                            text: root.selectedEntry ? root.selectedEntry.path : ""
                        }
                        Text {
                            visible: root.selectedEntry !== null && !root.selectedEntry.isDir
                            width: parent.width
                            wrapMode: Text.Wrap
                            font.family: AFOTheme.fontFamily
                            font.pixelSize: AFOTheme.fontCaption
                            color: AFOTheme.textMuted
                            text: root.selectedApp
                                  ? qsTr("Opens with: %1").arg(root.selectedApp.name)
                                  : qsTr("Opens with: No associated application")
                        }

                        Item { width: 1; height: AFOTheme.spacingSm }

                        AFOButton {
                            width: parent.width
                            small: true
                            variant: "secondary"
                            text: qsTr("Open With ▸")
                            visible: root.selectedEntry !== null && !root.selectedEntry.isDir
                            enabled: root.selectedEntry !== null
                            onClicked: {
                                root.openWithCandidates = fileModel.openWithCandidates(root.selectedEntry.path)
                                var pt = mapToItem(root.contentItem, 0, height)
                                root.rebuildOpenWithMenu()
                                contextMenu.popup(pt.x, pt.y)
                            }
                        }

                        AFOButton {
                            width: parent.width
                            small: true
                            text: qsTr("Open")
                            enabled: root.selectedEntry !== null
                            onClicked: root.openIndex(root.selectedIndex)
                        }
                        AFOButton {
                            width: parent.width
                            small: true
                            variant: "secondary"
                            text: qsTr("Rename")
                            enabled: root.selectedEntry !== null
                            onClicked: root.dialogMode = "rename"
                        }
                        AFOButton {
                            width: parent.width
                            small: true
                            variant: "secondary"
                            text: qsTr("Copy")
                            enabled: root.selectedEntry !== null
                            onClicked: fileModel.copyEntries([root.selectedEntry.path])
                        }
                        AFOButton {
                            width: parent.width
                            small: true
                            variant: "secondary"
                            text: qsTr("Cut")
                            enabled: root.selectedEntry !== null
                            onClicked: fileModel.cutEntries([root.selectedEntry.path])
                        }
                        AFOButton {
                            width: parent.width
                            small: true
                            variant: "secondary"
                            text: qsTr("Paste")
                            enabled: fileModel.clipboardCount > 0
                            onClicked: fileModel.pasteEntries()
                        }
                        AFOButton {
                            width: parent.width
                            small: true
                            variant: "secondary"
                            text: qsTr("Move to Trash")
                            enabled: root.selectedEntry !== null
                            onClicked: fileModel.trashEntry(root.selectedEntry.path)
                        }
                        AFOButton {
                            width: parent.width
                            small: true
                            variant: "danger"
                            text: qsTr("Delete Permanently")
                            enabled: root.selectedEntry !== null
                            onClicked: root.dialogMode = "delete"
                        }
                    }
                }
            }
        }

        // -- Status bar -----------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            color: AFOTheme.navyDark

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 1
                color: AFOTheme.navyBorder
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: AFOTheme.spacingSm
                anchors.rightMargin: AFOTheme.spacingSm
                spacing: AFOTheme.spacingMd

                Text {
                    Layout.fillWidth: true
                    font.family: AFOTheme.fontFamily
                    font.pixelSize: AFOTheme.fontCaption
                    color: AFOTheme.textMuted
                    elide: Text.ElideRight
                    text: fileModel.status
                }
                Text {
                    font.family: AFOTheme.fontFamily
                    font.pixelSize: AFOTheme.fontCaption
                    color: AFOTheme.textMuted
                    text: qsTr("%1 item(s)").arg(fileModel.count)
                }
            }
        }
    }

    // -- Sort dropdown ------------------------------------------------------
    MouseArea {
        anchors.fill: parent
        visible: root.sortOpen
        onClicked: root.sortOpen = false
    }
    Rectangle {
        visible: root.sortOpen
        x: sortButton.mapToItem(root.contentItem, 0, sortButton.height + 4).x
        y: sortButton.mapToItem(root.contentItem, 0, sortButton.height + 4).y
        width: 180
        height: sortColumn.height + AFOTheme.spacingSm
        color: AFOTheme.surface
        border.width: 1
        border.color: AFOTheme.navyBorder
        radius: AFOTheme.radiusMd
        z: 100

        Column {
            id: sortColumn
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: AFOTheme.spacingXs
            spacing: 2

            Repeater {
                model: [
                    { label: qsTr("Name (A–Z)"), key: "name", asc: true },
                    { label: qsTr("Name (Z–A)"), key: "name", asc: false },
                    { label: qsTr("Size (small first)"), key: "size", asc: true },
                    { label: qsTr("Size (large first)"), key: "size", asc: false },
                    { label: qsTr("Date (oldest first)"), key: "date", asc: true },
                    { label: qsTr("Date (newest first)"), key: "date", asc: false }
                ]
                delegate: Rectangle {
                    width: parent.width
                    height: 32
                    color: sortMouse.containsMouse ? AFOTheme.navyLight : "transparent"
                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: AFOTheme.spacingSm
                        verticalAlignment: Text.AlignVCenter
                        font.family: AFOTheme.fontFamily
                        font.pixelSize: AFOTheme.fontBody
                        color: (fileModel.sortKey === modelData.key && fileModel.sortAscending === modelData.asc)
                               ? AFOTheme.gold : AFOTheme.textPrimary
                        text: modelData.label
                    }
                    MouseArea {
                        id: sortMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            fileModel.sortKey = modelData.key
                            fileModel.sortAscending = modelData.asc
                            root.sortOpen = false
                        }
                    }
                }
            }
        }
    }

    // -- Context menu (right-click) ---------------------------------------
    // The menu always acts on the item that was right-clicked: the
    // delegate selects it first, so selection, Details, and the menu
    // target are the same item — never a stale selection.
    function showContextMenu(item, mouseX, mouseY) {
        var pt = item.mapToItem(root.contentItem, mouseX, mouseY)
        root.rebuildOpenWithMenu()
        contextMenu.popup(pt.x, pt.y)
    }

    // Dynamically created "Open With" items, so they can be removed
    // again on the next rebuild.
    property var openWithMenuItems: []

    // Rebuild the "Open With" submenu from the current candidates.
    // This is done imperatively right before the menu pops: an
    // Instantiator inside the Menu left the submenu empty on Qt 6.4,
    // so the submenu never opened.
    function rebuildOpenWithMenu() {
        for (var i = 0; i < root.openWithMenuItems.length; i++) {
            var old = root.openWithMenuItems[i]
            openWithMenu.removeItem(old)
            old.destroy()
        }
        root.openWithMenuItems = []
        if (root.openWithCandidates.length === 0) {
            // The empty-state row is created imperatively too: a
            // declarative MenuItem with visible:false still occupies a
            // row in the submenu, pushing the real items down.
            var empty = openWithEmptyComponent.createObject(null)
            openWithMenu.addItem(empty)
            root.openWithMenuItems.push(empty)
            return
        }
        for (var j = 0; j < root.openWithCandidates.length; j++) {
            var c = root.openWithCandidates[j]
            // Created parentless (addItem reparents it): creating with the
            // menu as parent warns "not placed in the graphics scene".
            var item = openWithItemComponent.createObject(null, {
                "text": c.name, "desktopId": c.desktopId
            })
            openWithMenu.addItem(item)
            root.openWithMenuItems.push(item)
        }
    }

    Component {
        id: openWithItemComponent
        MenuItem {
            property string desktopId
            onTriggered: fileModel.openWith(root.selectedEntry.path, desktopId)
        }
    }

    Component {
        id: openWithEmptyComponent
        MenuItem {
            text: qsTr("No associated application")
            enabled: false
        }
    }

    Menu {
        id: contextMenu

        MenuItem {
            text: qsTr("Open")
            enabled: root.selectedEntry !== null
            onTriggered: root.openIndex(root.selectedIndex)
        }
        Menu {
            id: openWithMenu
            title: qsTr("Open With")
            enabled: root.selectedEntry !== null && !root.selectedEntry.isDir
        }

        MenuSeparator {}

        MenuItem {
            text: qsTr("Rename")
            enabled: root.selectedEntry !== null
            onTriggered: root.dialogMode = "rename"
        }
        MenuItem {
            text: qsTr("Copy")
            enabled: root.selectedEntry !== null
            onTriggered: fileModel.copyEntries([root.selectedEntry.path])
        }
        MenuItem {
            text: qsTr("Cut")
            enabled: root.selectedEntry !== null
            onTriggered: fileModel.cutEntries([root.selectedEntry.path])
        }
        MenuItem {
            text: qsTr("Paste")
            enabled: fileModel.clipboardCount > 0
            onTriggered: fileModel.pasteEntries()
        }

        MenuSeparator {}

        MenuItem {
            text: qsTr("Move to Trash")
            enabled: root.selectedEntry !== null
            onTriggered: fileModel.trashEntry(root.selectedEntry.path)
        }
        MenuItem {
            text: qsTr("Delete Permanently")
            enabled: root.selectedEntry !== null
            onTriggered: root.dialogMode = "delete"
        }

        MenuSeparator {}

        MenuItem {
            text: qsTr("Properties")
            enabled: root.selectedEntry !== null
            onTriggered: root.dialogMode = "properties"
        }
    }

    // -- Dialog overlay (new folder / rename / confirm delete / properties) --
    Item {
        anchors.fill: parent
        visible: root.dialogMode !== ""
        z: 200

        Rectangle {
            anchors.fill: parent
            color: "#80000000"
            MouseArea { anchors.fill: parent }
        }

        AFOCard {
            width: 420
            height: root.dialogMode === "delete" ? 200
                    : root.dialogMode === "properties" ? 330 : 210
            anchors.centerIn: parent
            title: root.dialogMode === "newFolder" ? qsTr("New Folder")
                   : root.dialogMode === "rename" ? qsTr("Rename")
                   : root.dialogMode === "properties" ? qsTr("Properties")
                   : qsTr("Delete Permanently")

            content: Column {
                width: parent.width
                spacing: AFOTheme.spacingSm

                Text {
                    visible: root.dialogMode === "delete"
                    width: parent.width
                    wrapMode: Text.Wrap
                    font.family: AFOTheme.fontFamily
                    font.pixelSize: AFOTheme.fontBody
                    color: AFOTheme.textPrimary
                    text: root.selectedEntry
                          ? qsTr("Permanently delete “%1”? This cannot be undone.").arg(root.selectedEntry.name)
                          : ""
                }
                Column {
                    visible: root.dialogMode === "properties"
                    width: parent.width
                    spacing: AFOTheme.spacingXs

                    Repeater {
                        model: root.selectedEntry ? [
                            { label: qsTr("Name"), value: root.selectedEntry.name },
                            { label: qsTr("Type"), value: root.selectedEntry.type },
                            { label: qsTr("Size"), value: root.selectedEntry.sizeText },
                            { label: qsTr("Modified"), value: root.selectedEntry.modifiedText },
                            { label: qsTr("Location"), value: root.selectedEntry.path },
                            { label: qsTr("Opens with"), value: root.selectedEntry.isDir
                                      ? qsTr("AFO Files")
                                      : (root.selectedApp ? root.selectedApp.name
                                                          : qsTr("No associated application")) }
                        ] : []
                        delegate: Text {
                            width: parent.width
                            wrapMode: Text.Wrap
                            font.family: AFOTheme.fontFamily
                            font.pixelSize: AFOTheme.fontBody
                            color: AFOTheme.textPrimary
                            text: modelData.label + ": " + modelData.value
                        }
                    }
                }
                TextField {
                    id: dialogField
                    visible: root.dialogMode !== "delete"
                    width: parent.width
                    font.family: AFOTheme.fontFamily
                    font.pixelSize: AFOTheme.fontBody
                    color: AFOTheme.textPrimary
                    placeholderText: root.dialogMode === "newFolder" ? qsTr("Folder name") : qsTr("New name")
                    background: Rectangle {
                        color: AFOTheme.navyLight
                        radius: AFOTheme.radiusMd
                        border.width: 1
                        border.color: AFOTheme.navyBorder
                    }
                    onAccepted: root.dialogAccept()
                    Component.onCompleted: {
                        if (root.dialogMode === "rename" && root.selectedEntry)
                            text = root.selectedEntry.name
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: AFOTheme.spacingSm
                    Item { Layout.fillWidth: true }
                    AFOButton {
                        small: true
                        variant: "secondary"
                        visible: root.dialogMode !== "properties"
                        text: qsTr("Cancel")
                        onClicked: root.dialogMode = ""
                    }
                    AFOButton {
                        small: true
                        variant: root.dialogMode === "delete" ? "danger"
                                 : root.dialogMode === "properties" ? "secondary" : "primary"
                        text: root.dialogMode === "newFolder" ? qsTr("Create")
                              : root.dialogMode === "rename" ? qsTr("Rename")
                              : root.dialogMode === "properties" ? qsTr("Close")
                              : qsTr("Delete")
                        onClicked: root.dialogAccept()
                    }
                }
            }
        }
    }

    function dialogAccept() {
        if (root.dialogMode === "newFolder") {
            if (fileModel.createFolder(dialogField.text))
                root.dialogMode = ""
        } else if (root.dialogMode === "rename") {
            if (root.selectedEntry && fileModel.renameEntry(root.selectedEntry.path, dialogField.text))
                root.dialogMode = ""
        } else if (root.dialogMode === "delete") {
            if (root.selectedEntry)
                fileModel.deleteEntry(root.selectedEntry.path)
            root.dialogMode = ""
        } else if (root.dialogMode === "properties") {
            root.dialogMode = ""
        }
    }

    onDialogModeChanged: {
        if (root.dialogMode === "rename" && root.selectedEntry)
            dialogField.text = root.selectedEntry.name
        else if (root.dialogMode === "newFolder")
            dialogField.text = ""
        if (root.dialogMode !== "" && root.dialogMode !== "properties")
            dialogField.forceActiveFocus()
    }
}
