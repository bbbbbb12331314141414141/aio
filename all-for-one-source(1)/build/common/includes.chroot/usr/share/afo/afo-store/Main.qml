// Main.qml — AFO Store: browse and install apps for All For One.
//
// Original AFO app (not a Discover fork). Uses only afo-brand components
// and the AFOTheme singleton. App data comes from apps.json next to this
// file. Install state comes from the `storeBackend` context property
// (a C++ QObject backed by dpkg-query / flatpak, see src/StoreBackend.cpp).
// When no backend is present (e.g. under qmltestrunner) the store still
// browses, searches and shows details, but install state reads "unknown"
// and the Install button shows the exact command to run instead of
// pretending to install anything.
import QtQuick
import QtQuick.Controls
import AFO.Brand 1.0

ApplicationWindow {
    id: root
    width: 1100
    height: 700
    visible: true
    title: qsTr("AFO Store")
    color: AFOTheme.navyDark

    // Backend supplied by the C++ launcher as context property
    // `storeBackend`; null when the app runs without it.
    property var backend: (typeof storeBackend !== "undefined") ? storeBackend : null

    property var categories: [
        { "name": "All", "icon": "icon-grid" },
        { "name": "Games", "icon": "icon-grid" },
        { "name": "Internet", "icon": "icon-home" },
        { "name": "Media", "icon": "icon-star" },
        { "name": "Office", "icon": "icon-folder" },
        { "name": "Development", "icon": "icon-list" },
        { "name": "System", "icon": "icon-settings" },
        { "name": "Utilities", "icon": "icon-download" },
        { "name": "Education", "icon": "icon-info" }
    ]

    property var allApps: []
    property string currentCategory: "All"
    property string query: ""
    property string selectedPackage: ""
    property string statusMessage: qsTr("Loading catalogue…")
    property string actionLogText: ""
    property bool appsLoaded: false
    // Source health, refreshed by refreshSources(): null until the
    // first refresh. Shapes match the backend JSON:
    // flathubState {flatpakInstalled, flathubConfigured, message},
    // snapdState {snapInstalled, snapdResponding, message}.
    property var flathubState: null
    property var snapdState: null
    // In-flight install/remove state. busy disables the action
    // buttons; progressPercent is -1 for indeterminate (the command
    // has not reported a percentage yet) or 0-100.
    property bool busy: false
    property string pendingKind: ""
    property string pendingAppName: ""
    property string pendingAction: ""
    property string pendingPackage: ""
    property int progressPercent: -1
    property string progressDetail: ""

    property alias visibleModel: visibleModelItem

    ListModel { id: visibleModelItem }

    function selectedAppObj() {
        if (root.selectedPackage === "") return null
        for (var i = 0; i < root.allApps.length; i++) {
            if (root.allApps[i].package === root.selectedPackage)
                return root.allApps[i]
        }
        return null
    }

    function installCommandFor(app, action) {
        if (app.source === "Flatpak") {
            if (action === "remove") return "flatpak uninstall --system -y --noninteractive " + app.flatpakId
            return "flatpak install --system -y --noninteractive flathub " + app.flatpakId
        }
        if (app.source === "Snap") {
            if (action === "remove") return "pkexec snap remove " + app.package
            return "pkexec snap install " + app.package
        }
        if (action === "remove") return "pkexec apt remove -y " + app.package
        return "pkexec apt install -y " + app.package
    }

    // Ask the backend whether the Flathub remote is configured and
    // whether snapd is present and responding. Without a backend both
    // report unavailable so the UI says so instead of guessing.
    function refreshSources() {
        if (root.backend === null) {
            root.flathubState = { "flatpakInstalled": false, "flathubConfigured": false,
                                  "message": qsTr("No install backend in this session.") }
            root.snapdState = { "snapInstalled": false, "snapdResponding": false,
                                "message": qsTr("No install backend in this session.") }
            return
        }
        try {
            root.flathubState = JSON.parse(root.backend.checkFlathub())
        } catch (e) {
            root.flathubState = { "flatpakInstalled": false, "flathubConfigured": false,
                                  "message": qsTr("Backend error: ") + e }
        }
        try {
            root.snapdState = JSON.parse(root.backend.checkSnapd())
        } catch (e) {
            root.snapdState = { "snapInstalled": false, "snapdResponding": false,
                                "message": qsTr("Backend error: ") + e }
        }
    }

    // -- Async task plumbing ----------------------------------------------
    // Install/remove/Add-Flathub run in the backend without blocking
    // the UI thread; progress and the final result arrive through
    // the backend's taskProgress/taskFinished signals (Connections
    // below). An older backend binary without startAction (e.g. new
    // QML delivered by the branding updater onto an older image)
    // falls back to the synchronous call, with the busy/progress
    // state still set first so the button state is honest.

    function backendIsAsync() {
        return root.backend !== null
            && typeof root.backend.startAction === "function"
            && typeof root.backend.startAddFlathub === "function"
    }

    function beginPending(kind, appName, action, packageName) {
        root.busy = true
        root.pendingKind = kind
        root.pendingAppName = appName
        root.pendingAction = action
        root.pendingPackage = packageName
        root.progressPercent = -1
        root.progressDetail = ""
        root.actionLogText = ""
        if (packageName !== "")
            root.setAppInstalling(packageName, true)
    }

    function clearPending() {
        if (root.pendingPackage !== "")
            root.setAppInstalling(root.pendingPackage, false)
        root.busy = false
        root.pendingKind = ""
        root.pendingAppName = ""
        root.pendingAction = ""
        root.pendingPackage = ""
        root.progressPercent = -1
        root.progressDetail = ""
    }

    function setAppInstalling(packageName, installing) {
        for (var i = 0; i < root.allApps.length; i++) {
            if (root.allApps[i].package === packageName)
                root.allApps[i].installing = installing
        }
        root.rebuildVisible()
    }

    // Reflect one app's confirmed install state (from the backend's
    // post-action re-query) without re-checking the whole catalogue.
    function setAppInstalled(packageName, installed) {
        for (var i = 0; i < root.allApps.length; i++) {
            if (root.allApps[i].package === packageName) {
                root.allApps[i].installed = installed
                root.allApps[i].stateNote = installed ? "installed"
                                                      : "not-installed"
                if (!installed)
                    root.allApps[i].installedVersion = ""
            }
        }
        root.rebuildVisible()
    }

    function pendingLabel() {
        if (root.pendingKind === "addFlathub")
            return qsTr("Adding the Flathub remote")
        if (root.pendingAction === "remove")
            return qsTr("Removing ") + root.pendingAppName
        return qsTr("Installing ") + root.pendingAppName
    }

    function handleTaskProgress(kind, percent, detail) {
        if (!root.busy)
            return
        if (kind !== root.pendingKind
                && !(kind === "action" && root.pendingKind === "installSnapd"))
            return
        root.progressPercent = percent
        if (detail)
            root.progressDetail = detail
        root.statusMessage = root.pendingLabel() + "…"
            + (percent >= 0 ? " " + percent + "%" : "")
    }

    function handleTaskFinished(kind, resultJson) {
        var result = null
        try {
            result = JSON.parse(resultJson)
        } catch (e) {
            result = { "command": "", "exitCode": -1, "stdout": "",
                       "stderr": "", "installed": false, "ok": false,
                       "message": qsTr("Backend error: ") + e }
        }
        if (kind === "addFlathub")
            root.finishAddFlathub(result)
        else if (root.pendingKind === "installSnapd")
            root.finishInstallSnapd(result)
        else
            root.finishAction(result)
    }

    Connections {
        target: root.backend
        ignoreUnknownSignals: true
        function onTaskProgress(kind, percent, detail) {
            root.handleTaskProgress(kind, percent, detail)
        }
        function onTaskFinished(kind, resultJson) {
            root.handleTaskFinished(kind, resultJson)
        }
    }

    // Add the Flathub remote (user-approved, via pkexec in the
    // backend), then re-check sources and install state.
    function doAddFlathub() {
        if (root.backend === null || root.busy) return
        root.beginPending("addFlathub", "", "", "")
        root.statusMessage = qsTr("Adding the Flathub remote…")
        if (root.backendIsAsync()) {
            if (!root.backend.startAddFlathub())
                root.finishAddFlathub({ "ok": false, "command": "",
                    "message": qsTr("Another install is already running.") })
            return
        }
        var result = null
        try {
            result = JSON.parse(root.backend.addFlathub())
        } catch (e) {
            result = { "ok": false, "message": qsTr("Backend error: ") + e, "command": "" }
        }
        root.finishAddFlathub(result)
    }

    function finishAddFlathub(result) {
        root.actionLogText = qsTr("Command: ") + (result.command || "") + "\n"
            + (result.message || "")
        root.clearPending()
        root.refreshSources()
        if (result.ok) {
            root.statusMessage = qsTr("Flathub added — Flatpak apps can now be installed.")
            root.refreshInstalled()
        } else {
            root.statusMessage = qsTr("Could not add Flathub — see the detail panel.")
        }
    }

    // Install the snapd Debian package (user-approved, via pkexec in
    // the backend), then re-check sources and install state.
    function doInstallSnapd() {
        if (root.backend === null || root.busy) return
        root.beginPending("installSnapd", "snapd", "install", "")
        root.statusMessage = qsTr("Installing snapd…")
        if (root.backendIsAsync()) {
            if (!root.backend.startAction("install", "snapd", "Debian", ""))
                root.finishInstallSnapd({ "ok": false, "exitCode": -1,
                    "command": "pkexec apt install -y snapd", "stdout": "",
                    "stderr": "",
                    "message": qsTr("Another install is already running.") })
            return
        }
        var result = null
        try {
            result = JSON.parse(root.backend.runAction("install", "snapd", "Debian", ""))
        } catch (e) {
            result = { "ok": false, "message": qsTr("Backend error: ") + e,
                       "command": "pkexec apt install -y snapd", "exitCode": -1,
                       "stdout": "", "stderr": "" }
        }
        root.finishInstallSnapd(result)
    }

    function finishInstallSnapd(result) {
        var log = qsTr("Command: ") + result.command + "\n"
                + qsTr("Exit code: ") + result.exitCode + "\n"
        if (result.stdout) log += result.stdout + "\n"
        if (result.stderr) log += result.stderr + "\n"
        if (result.message) log += result.message + "\n"
        root.actionLogText = log
        root.clearPending()
        root.refreshSources()
        if (result.ok) {
            root.statusMessage = qsTr("snapd installed — Snap apps can now be installed.")
            root.refreshInstalled()
        } else {
            root.statusMessage = qsTr("snapd install did not complete — see the detail panel.")
        }
    }

    function loadApps() {
        var xhr = new XMLHttpRequest()
        try {
            xhr.open("GET", "apps.json", false)
            xhr.send()
        } catch (e) {
            root.statusMessage = qsTr("Could not load apps.json: ") + e
            root.appsLoaded = true
            return
        }
        if (xhr.status !== 200 && xhr.status !== 0) {
            root.statusMessage = qsTr("Could not load apps.json (HTTP ") + xhr.status + ")"
            root.appsLoaded = true
            return
        }
        var data = null
        try {
            data = JSON.parse(xhr.responseText)
        } catch (e) {
            root.statusMessage = qsTr("apps.json is not valid JSON: ") + e
            root.appsLoaded = true
            return
        }
        root.allApps = data.apps
        for (var i = 0; i < root.allApps.length; i++) {
            root.allApps[i].installed = false
            root.allApps[i].installedVersion = ""
            root.allApps[i].stateNote = "unknown"
            root.allApps[i].installing = false
        }
        root.appsLoaded = true
        root.rebuildVisible()
        root.refreshInstalled()
        root.refreshSources()
        root.statusMessage = qsTr("Catalogue loaded: ") + root.allApps.length + qsTr(" apps (Debian, Flathub and Snap).")
    }

    function rebuildVisible() {
        var q = root.query.toLowerCase()
        visibleModel.clear()
        for (var i = 0; i < root.allApps.length; i++) {
            var app = root.allApps[i]
            if (root.currentCategory !== "All" && app.category !== root.currentCategory)
                continue
            if (q !== "") {
                var hay = (app.name + " " + app.description + " " + app.package
                           + " " + app.category + " " + app.source).toLowerCase()
                if (hay.indexOf(q) === -1)
                    continue
            }
            visibleModel.append({
                "name": app.name,
                "package": app.package,
                "category": app.category,
                "description": app.description,
                "detail": app.detail,
                "source": app.source,
                "component": app.component,
                "flatpakId": app.flatpakId,
                "icon": app.icon,
                "archNote": app.archNote,
                "installed": app.installed,
                "installing": app.installing === true,
                "installedVersion": app.installedVersion,
                "stateNote": app.stateNote,
                "appIndex": i
            })
        }
    }

    function refreshInstalled() {
        if (!root.appsLoaded) return
        for (var i = 0; i < root.allApps.length; i++) {
            var app = root.allApps[i]
            if (root.backend === null) {
                app.installed = false
                app.installedVersion = ""
                app.stateNote = "unknown"
                continue
            }
            var result = null
            try {
                result = JSON.parse(root.backend.checkStatus(app.package, app.source, app.flatpakId))
            } catch (e) {
                result = { "installed": false, "version": "", "state": "unknown",
                           "message": "Backend error: " + e }
            }
            app.installed = result.installed === true
            app.installedVersion = result.version ? result.version : ""
            app.stateNote = result.state ? result.state : "unknown"
        }
        root.rebuildVisible()
    }

    function selectAppByVisibleIndex(visibleIndex) {
        if (visibleIndex < 0 || visibleIndex >= visibleModel.count) {
            root.selectedPackage = ""
            root.actionLogText = ""
            return
        }
        root.selectedPackage = visibleModel.get(visibleIndex).package
        root.actionLogText = ""
    }

    function doAction() {
        var app = root.selectedAppObj()
        if (app === null || root.busy) return
        var action = app.installed ? "remove" : "install"
        if (root.backend === null) {
            var cmd = root.installCommandFor(app, action)
            root.actionLogText = qsTr("No install backend in this session.\nRun in a terminal:\n") + cmd
            root.statusMessage = qsTr("Install backend unavailable — the exact command is shown in the detail panel.")
            return
        }
        // Busy/progress state first: the button disables, the tile
        // and detail panel read "Installing…", and the progress bar
        // appears before the command starts, so there is never a
        // silent frozen-looking window during a download.
        root.beginPending("action", app.name, action, app.package)
        root.statusMessage = (action === "install" ? qsTr("Installing ") : qsTr("Removing ")) + app.name + "…"
        if (root.backendIsAsync()) {
            if (!root.backend.startAction(action, app.package, app.source, app.flatpakId)) {
                root.finishAction({ "command": root.installCommandFor(app, action),
                    "exitCode": -1, "stdout": "", "stderr": "",
                    "installed": app.installed, "ok": false,
                    "message": qsTr("Another install is already running.") })
            }
            return
        }
        var result = null
        try {
            result = JSON.parse(root.backend.runAction(action, app.package, app.source, app.flatpakId))
        } catch (e) {
            result = { "command": root.installCommandFor(app, action), "exitCode": -1,
                       "stdout": "", "stderr": "", "installed": app.installed,
                       "ok": false, "message": "Backend error: " + e }
        }
        root.finishAction(result)
    }

    function finishAction(result) {
        var appName = root.pendingAppName
        var action = root.pendingAction
        var packageName = root.pendingPackage
        var log = qsTr("Command: ") + result.command + "\n"
                + qsTr("Exit code: ") + result.exitCode + "\n"
        if (result.stdout) log += result.stdout + "\n"
        if (result.stderr) log += result.stderr + "\n"
        if (result.message) log += result.message + "\n"
        root.actionLogText = log
        // The backend re-queried the real state after the command;
        // show exactly that ("Installed" / "Not installed"), then
        // clear the installing state.
        if (packageName !== "" && result.installed !== undefined)
            root.setAppInstalled(packageName, result.installed === true)
        root.clearPending()
        if (result.ok) {
            root.statusMessage = action === "install"
                ? appName + qsTr(" installed.")
                : appName + qsTr(" removed.")
        } else {
            root.statusMessage = (action === "install" ? qsTr("Install of ") : qsTr("Removal of "))
                + appName + qsTr(" did not complete (exit code ") + result.exitCode
                + qsTr(") — see the detail panel.")
        }
    }

    Component.onCompleted: loadApps()

    // -- Header ------------------------------------------------------------
    AFOHeader {
        id: header
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        title: qsTr("AFO Store")
        subtitle: qsTr("Apps for All For One — Debian, Flathub and Snap")
        showSearch: true
        searchContent: AFOSearchField {
            id: searchField
            objectName: "searchField"
            anchors.fill: parent
            placeholderText: qsTr("Search apps…")
            onTextChanged: {
                root.query = text
                root.rebuildVisible()
            }
        }
    }

    // -- Body: sidebar + grid + detail -------------------------------------
    Row {
        id: body
        anchors.top: header.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: statusBar.top

        Rectangle {
            id: sidebar
            width: AFOTheme.sidebarWidth
            height: body.height
            color: AFOTheme.navyDark

            Column {
                anchors.fill: parent
                anchors.margins: AFOTheme.spacingSm
                spacing: AFOTheme.spacingXs

                AFOSectionTitle {
                    text: qsTr("Categories")
                }

                Repeater {
                    model: root.categories
                    delegate: AFOSidebarItem {
                        objectName: "category-" + modelData.name
                        width: sidebar.width - AFOTheme.spacingMd
                        text: modelData.name
                        iconSource: Qt.resolvedUrl("../afo-brand/assets/" + modelData.icon + ".svg")
                        selected: root.currentCategory === modelData.name
                        onClicked: {
                            root.currentCategory = modelData.name
                            root.rebuildVisible()
                        }
                    }
                }

                Text {
                    width: parent.width
                    text: qsTr("Sources")
                    font.family: AFOTheme.fontFamily
                    font.pixelSize: AFOTheme.fontCaption
                    font.bold: true
                    color: AFOTheme.textMuted
                }
                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: qsTr("Debian · Flathub · Snap")
                    font.family: AFOTheme.fontFamily
                    font.pixelSize: AFOTheme.fontCaption
                    color: AFOTheme.textMuted
                }
                Text {
                    id: flathubStatusText
                    objectName: "flathubStatusText"
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: root.flathubState === null
                          ? qsTr("Flathub: checking…")
                          : (root.flathubState.flathubConfigured
                             ? qsTr("Flathub: ready")
                             : qsTr("Flathub: not configured"))
                    font.family: AFOTheme.fontFamily
                    font.pixelSize: AFOTheme.fontCaption
                    font.bold: true
                    color: root.flathubState !== null && root.flathubState.flathubConfigured
                           ? AFOTheme.accentGreen : AFOTheme.gold
                }
                Text {
                    id: snapdStatusText
                    objectName: "snapdStatusText"
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: root.snapdState === null
                          ? qsTr("Snap: checking…")
                          : (root.snapdState.snapdResponding
                             ? qsTr("Snap: ready")
                             : (root.snapdState.snapInstalled
                                ? qsTr("Snap: snapd not running")
                                : qsTr("Snap: snapd not installed")))
                    font.family: AFOTheme.fontFamily
                    font.pixelSize: AFOTheme.fontCaption
                    font.bold: true
                    color: root.snapdState !== null && root.snapdState.snapdResponding
                           ? AFOTheme.accentGreen : AFOTheme.gold
                }
            }

            Rectangle {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 1
                color: AFOTheme.navyBorder
            }
        }

        Item {
            id: gridArea
            width: body.width - sidebar.width - (root.selectedPackage !== "" ? detailPanel.width : 0)
            height: body.height

            AFOSectionTitle {
                id: sectionTitle
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: AFOTheme.spacingMd
                text: root.currentCategory === "All"
                      ? qsTr("All apps")
                      : root.currentCategory
                actionText: visibleModel.count + qsTr(" apps")
                showAction: true
            }

            GridView {
                id: appGrid
                objectName: "appGrid"
                anchors.top: sectionTitle.bottom
                anchors.topMargin: AFOTheme.spacingSm
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: AFOTheme.spacingMd
                clip: true
                cellWidth: width / (root.selectedPackage !== "" ? 2 : 3)
                cellHeight: 172
                model: visibleModel
                delegate: Item {
                    width: appGrid.cellWidth
                    height: appGrid.cellHeight

                    AFOCard {
                        anchors.fill: parent
                        anchors.margins: AFOTheme.spacingXs
                        showTitle: false
                        border.color: root.selectedPackage === model.package
                                      ? AFOTheme.heroRed : AFOTheme.navyBorder
                        border.width: root.selectedPackage === model.package ? 2 : 1

                        Column {
                            anchors.fill: parent
                            spacing: AFOTheme.spacingXs

                            Row {
                                spacing: AFOTheme.spacingSm
                                width: parent.width

                                Rectangle {
                                    width: 48
                                    height: 48
                                    radius: AFOTheme.radiusMd
                                    color: AFOTheme.navyLight
                                    border.width: 1
                                    border.color: AFOTheme.navyBorder

                                    Text {
                                        anchors.centerIn: parent
                                        text: model.name.charAt(0)
                                        font.family: AFOTheme.fontFamilyDisplay
                                        font.pixelSize: AFOTheme.fontHeading
                                        font.bold: true
                                        color: AFOTheme.gold
                                    }
                                }

                                Column {
                                    width: parent.width - 48 - AFOTheme.spacingSm
                                    spacing: 2

                                    Text {
                                        width: parent.width
                                        text: model.name
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontBody
                                        font.bold: true
                                        color: AFOTheme.textPrimary
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        width: parent.width
                                        text: model.source
                                              + (model.component !== "" && model.component !== "flathub"
                                                 ? " · " + model.component : "")
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontCaption
                                        color: AFOTheme.textMuted
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            Text {
                                width: parent.width
                                text: model.description
                                font.family: AFOTheme.fontFamily
                                font.pixelSize: AFOTheme.fontCaption
                                color: AFOTheme.textMuted
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }

                            Row {
                                spacing: AFOTheme.spacingXs
                                width: parent.width

                                AFOChip {
                                    text: model.category
                                }
                                Item { width: 1; height: 1 }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: model.installing
                                          ? qsTr("Installing…")
                                          : (model.stateNote === "unknown"
                                             ? qsTr("State unknown")
                                             : (model.installed ? qsTr("Installed") : qsTr("Not installed")))
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontCaption
                                    font.bold: true
                                    color: (model.installing || model.stateNote === "unknown")
                                           ? AFOTheme.gold
                                           : (model.installed ? AFOTheme.accentGreen : AFOTheme.textMuted)
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.selectAppByVisibleIndex(index)
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: root.appsLoaded && visibleModel.count === 0
                text: qsTr("No apps match your search.")
                font.family: AFOTheme.fontFamily
                font.pixelSize: AFOTheme.fontSubtitle
                color: AFOTheme.textMuted
            }
        }

        AFOCard {
            id: detailPanel
            objectName: "detailPanel"
            visible: root.selectedPackage !== ""
            width: 340
            height: body.height
            showTitle: false

            ScrollView {
                anchors.fill: parent
                clip: true

                Column {
                    width: detailPanel.width - AFOTheme.spacingMd * 2 - 14
                    spacing: AFOTheme.spacingSm

                    Row {
                        spacing: AFOTheme.spacingSm
                        width: parent.width

                        Rectangle {
                            width: 56
                            height: 56
                            radius: AFOTheme.radiusMd
                            color: AFOTheme.navyLight
                            border.width: 1
                            border.color: AFOTheme.navyBorder

                            Text {
                                anchors.centerIn: parent
                                text: root.selectedAppObj() ? root.selectedAppObj().name.charAt(0) : ""
                                font.family: AFOTheme.fontFamilyDisplay
                                font.pixelSize: AFOTheme.fontTitle
                                font.bold: true
                                color: AFOTheme.gold
                            }
                        }

                        Column {
                            width: parent.width - 56 - AFOTheme.spacingSm
                            spacing: 2

                            Text {
                                id: detailName
                                objectName: "detailName"
                                width: parent.width
                                text: root.selectedAppObj() ? root.selectedAppObj().name : ""
                                font.family: AFOTheme.fontFamily
                                font.pixelSize: AFOTheme.fontHeading
                                font.bold: true
                                color: AFOTheme.textPrimary
                                wrapMode: Text.WordWrap
                            }
                            Text {
                                width: parent.width
                                text: root.selectedAppObj()
                                      ? root.selectedAppObj().source + " · " + root.selectedAppObj().category
                                      : ""
                                font.family: AFOTheme.fontFamily
                                font.pixelSize: AFOTheme.fontCaption
                                color: AFOTheme.textMuted
                            }
                        }
                    }

                    Row {
                        spacing: AFOTheme.spacingXs
                        AFOChip {
                            text: root.selectedAppObj() ? root.selectedAppObj().category : ""
                            highlighted: true
                        }
                        AFOChip {
                            text: root.selectedAppObj()
                                  ? (root.selectedAppObj().installing
                                     ? qsTr("Installing…")
                                     : (root.selectedAppObj().stateNote === "unknown"
                                        ? qsTr("State unknown")
                                        : (root.selectedAppObj().installed ? qsTr("Installed") : qsTr("Not installed"))))
                                  : ""
                            gold: root.selectedAppObj() ? root.selectedAppObj().installed : false
                        }
                    }

                    Text {
                        width: parent.width
                        text: root.selectedAppObj() ? root.selectedAppObj().detail : ""
                        font.family: AFOTheme.fontFamily
                        font.pixelSize: AFOTheme.fontBody
                        color: AFOTheme.textPrimary
                        wrapMode: Text.WordWrap
                    }

                    Text {
                        width: parent.width
                        text: root.selectedAppObj()
                              ? qsTr("Package: ") + root.selectedAppObj().package
                              : ""
                        font.family: AFOTheme.fontFamily
                        font.pixelSize: AFOTheme.fontBody
                        color: AFOTheme.textPrimary
                        wrapMode: Text.WrapAnywhere
                    }
                    Text {
                        width: parent.width
                        text: root.selectedAppObj()
                              ? qsTr("Source: ") + root.selectedAppObj().source
                                + (root.selectedAppObj().component !== "flathub"
                                   ? " (" + root.selectedAppObj().component + ")" : " (Flathub)")
                              : ""
                        font.family: AFOTheme.fontFamily
                        font.pixelSize: AFOTheme.fontBody
                        color: AFOTheme.textPrimary
                    }
                    Text {
                        width: parent.width
                        visible: root.selectedAppObj() ? root.selectedAppObj().installed : false
                        text: root.selectedAppObj()
                              ? qsTr("Installed version: ") + root.selectedAppObj().installedVersion
                              : ""
                        font.family: AFOTheme.fontFamily
                        font.pixelSize: AFOTheme.fontBody
                        color: AFOTheme.textPrimary
                        wrapMode: Text.WrapAnywhere
                    }
                    Text {
                        width: parent.width
                        visible: root.selectedAppObj()
                                 ? root.selectedAppObj().archNote !== "" : false
                        text: root.selectedAppObj() ? root.selectedAppObj().archNote : ""
                        font.family: AFOTheme.fontFamily
                        font.pixelSize: AFOTheme.fontCaption
                        font.bold: true
                        color: AFOTheme.gold
                        wrapMode: Text.WordWrap
                    }

                    Text {
                        id: flathubWarning
                        objectName: "flathubWarning"
                        width: parent.width
                        visible: root.selectedAppObj() !== null
                                 && root.selectedAppObj().source === "Flatpak"
                                 && root.flathubState !== null
                                 && !root.flathubState.flathubConfigured
                        text: root.flathubState ? root.flathubState.message : ""
                        font.family: AFOTheme.fontFamily
                        font.pixelSize: AFOTheme.fontCaption
                        font.bold: true
                        color: AFOTheme.gold
                        wrapMode: Text.WordWrap
                    }

                    AFOButton {
                        id: addFlathubButton
                        objectName: "addFlathubButton"
                        visible: flathubWarning.visible
                        text: qsTr("Add Flathub")
                        enabled: !root.busy
                        variant: "primary"
                        small: true
                        onClicked: root.doAddFlathub()
                    }

                    Text {
                        id: snapdWarning
                        objectName: "snapdWarning"
                        width: parent.width
                        visible: root.selectedAppObj() !== null
                                 && root.selectedAppObj().source === "Snap"
                                 && root.snapdState !== null
                                 && !root.snapdState.snapdResponding
                        text: root.snapdState ? root.snapdState.message : ""
                        font.family: AFOTheme.fontFamily
                        font.pixelSize: AFOTheme.fontCaption
                        font.bold: true
                        color: AFOTheme.gold
                        wrapMode: Text.WordWrap
                    }

                    AFOButton {
                        id: installSnapdButton
                        objectName: "installSnapdButton"
                        visible: snapdWarning.visible
                                 && root.snapdState !== null
                                 && !root.snapdState.snapInstalled
                        text: qsTr("Install snapd")
                        enabled: !root.busy
                        variant: "primary"
                        small: true
                        onClicked: root.doInstallSnapd()
                    }

                    AFOButton {
                        id: installButton
                        objectName: "installButton"
                        enabled: !root.busy
                        text: root.busy && root.pendingPackage !== ""
                                  && root.selectedAppObj()
                                  && root.pendingPackage === root.selectedAppObj().package
                              ? (root.pendingAction === "remove" ? qsTr("Removing…") : qsTr("Installing…"))
                              : (root.selectedAppObj()
                                 ? (root.selectedAppObj().installed ? qsTr("Remove") : qsTr("Install"))
                                 : qsTr("Install"))
                        variant: root.selectedAppObj() && root.selectedAppObj().installed
                                 ? "danger" : "primary"
                        onClicked: root.doAction()
                    }

                    // Install progress: always visible while a task
                    // runs. Determinate when the command reports a
                    // percentage, an animated indeterminate segment
                    // until then — never a silent frozen window.
                    Column {
                        id: progressColumn
                        objectName: "installProgress"
                        width: parent.width
                        spacing: AFOTheme.spacingXs
                        visible: root.busy

                        Text {
                            id: progressLabel
                            objectName: "progressLabel"
                            width: parent.width
                            text: root.pendingLabel() + "…"
                                  + (root.progressPercent >= 0
                                     ? " " + root.progressPercent + "%" : "")
                            font.family: AFOTheme.fontFamily
                            font.pixelSize: AFOTheme.fontCaption
                            font.bold: true
                            color: AFOTheme.gold
                            wrapMode: Text.WordWrap
                        }

                        Rectangle {
                            id: progressTrack
                            width: parent.width
                            height: 10
                            radius: 5
                            color: AFOTheme.navyLight
                            border.width: 1
                            border.color: AFOTheme.navyBorder
                            clip: true

                            Rectangle {
                                id: progressFill
                                objectName: "installProgressFill"
                                height: parent.height
                                radius: 5
                                color: AFOTheme.accentGreen
                                width: root.progressPercent >= 0
                                       ? parent.width * root.progressPercent / 100
                                       : parent.width * 0.35
                                x: 0

                                SequentialAnimation on x {
                                    running: root.busy
                                             && root.progressPercent < 0
                                    loops: Animation.Infinite
                                    NumberAnimation {
                                        from: -progressTrack.width * 0.35
                                        to: progressTrack.width
                                        duration: 1200
                                        easing.type: Easing.InOutQuad
                                    }
                                }
                            }
                        }

                        Text {
                            width: parent.width
                            visible: root.progressDetail !== ""
                            text: root.progressDetail
                            font.family: AFOTheme.fontFamily
                            font.pixelSize: AFOTheme.fontCaption
                            color: AFOTheme.textMuted
                            elide: Text.ElideRight
                        }
                    }

                    AFOButton {
                        text: qsTr("Close")
                        variant: "ghost"
                        small: true
                        onClicked: {
                            root.selectedPackage = ""
                            root.actionLogText = ""
                        }
                    }

                    Text {
                        id: actionLog
                        objectName: "actionLog"
                        width: parent.width
                        visible: root.actionLogText !== ""
                        text: root.actionLogText
                        font.family: "DejaVu Sans Mono, monospace"
                        font.pixelSize: AFOTheme.fontCaption
                        color: AFOTheme.textMuted
                        wrapMode: Text.WrapAnywhere
                    }
                }
            }
        }
    }

    // -- Status bar ----------------------------------------------------------
    Rectangle {
        id: statusBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 28
        color: AFOTheme.navyDark

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 1
            color: AFOTheme.navyBorder
        }

        Text {
            anchors.left: parent.left
            anchors.leftMargin: AFOTheme.spacingMd
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 220
            text: root.statusMessage
            font.family: AFOTheme.fontFamily
            font.pixelSize: AFOTheme.fontCaption
            color: AFOTheme.textMuted
            elide: Text.ElideRight
        }

        Text {
            anchors.right: parent.right
            anchors.rightMargin: AFOTheme.spacingMd
            anchors.verticalCenter: parent.verticalCenter
            text: visibleModel.count + " / " + root.allApps.length + qsTr(" apps")
            font.family: AFOTheme.fontFamily
            font.pixelSize: AFOTheme.fontCaption
            color: AFOTheme.textMuted
        }
    }
}
