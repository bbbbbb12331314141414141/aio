// tst_store.qml — headless runtime tests for the AFO Store.
//
// Run with:
//   QML_XHR_ALLOW_FILE_READ=1 QML_IMPORT_PATH=<tmp>/AFO-parent \
//     xvfb-run -a qmltestrunner -input tst_store.qml
// The launcher script builds the AFO/Brand import tree the same way;
// see README.md. The stub backend below stands in for the C++
// StoreBackend so the tests run without touching the real system:
// only "vlc" reports as installed.
//
// Exercises: catalogue load, category filtering, search filtering,
// detail view, installed-state display, and the honest install-error
// path (backend reports the command instead of faking success).
import QtQuick
import QtTest

TestCase {
    id: testCase
    name: "AFOStore"
    when: true

    property var stubBackend: QtObject {
        signal taskProgress(string kind, int percent, string detail)
        signal taskFinished(string kind, string resultJson)
        property string lastAction: ""
        property string lastPackage: ""
        property string lastSource: ""
        property string lastFlatpakId: ""
        function startAction(action, pkg, source, flatpakId) {
            lastAction = action
            lastPackage = pkg
            lastSource = source
            lastFlatpakId = flatpakId
            taskProgress("action", -1, "Starting…")
            return true
        }
        function startAddFlathub() {
            taskProgress("addFlathub", -1, "Starting…")
            return true
        }
        function finishStubAction(ok, installed, message) {
            var cmd = lastSource === "Flatpak"
                ? "flatpak install --system -y --noninteractive flathub " + lastFlatpakId
                : (lastSource === "Snap"
                   ? "pkexec snap install " + lastPackage
                   : "pkexec apt install -y " + lastPackage)
            taskFinished("action", JSON.stringify({
                "command": cmd, "exitCode": ok ? 0 : -1, "stdout": "",
                "stderr": "", "installed": installed, "ok": ok,
                "message": message }))
        }
        function checkStatus(pkg, source, flatpakId) {
            if (pkg === "vlc")
                return JSON.stringify({ "installed": true, "version": "3.0.21",
                                        "state": "installed", "message": "" })
            if (source === "Flatpak")
                return JSON.stringify({ "installed": false, "version": "",
                                        "state": "unknown",
                                        "message": "flatpak is not installed" })
            if (source === "Snap")
                return JSON.stringify({ "installed": false, "version": "",
                                        "state": "unknown",
                                        "message": "snapd is not installed" })
            return JSON.stringify({ "installed": false, "version": "",
                                    "state": "not-installed", "message": "" })
        }
        function runAction(action, pkg, source, flatpakId) {
            var cmd = source === "Flatpak"
                ? "flatpak install --system -y --noninteractive flathub " + flatpakId
                : (source === "Snap"
                   ? "pkexec snap install " + pkg
                   : "pkexec apt install -y " + pkg)
            return JSON.stringify({ "command": cmd, "exitCode": -1,
                                    "stdout": "", "stderr": "",
                                    "installed": false, "ok": false,
                                    "message": "pkexec is not available in the test run" })
        }
        function checkFlathub() {
            return JSON.stringify({ "flatpakInstalled": true, "flathubConfigured": false,
                                    "remotes": [],
                                    "message": "Flathub is not configured. Add it to install Flatpak apps." })
        }
        function addFlathub() {
            return JSON.stringify({ "command": "pkexec flatpak remote-add --system --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo",
                                    "exitCode": 0, "stdout": "", "stderr": "",
                                    "ok": true, "message": "Flathub added." })
        }
        function checkSnapd() {
            return JSON.stringify({ "snapInstalled": false, "snapdResponding": false,
                                    "message": "snapd is not installed. Install the snapd package (Debian) to enable Snap apps." })
        }
    }

    property var storeWindow: null

    // TestCase findChild() does not reach Repeater delegates, so walk
    // the QObject tree ourselves (children + Window contentItem).
    function findDescendant(obj, name) {
        if (obj === null || obj === undefined) return null
        try {
            if (obj.objectName === name) return obj
        } catch (e) {}
        var kids = []
        try { kids = obj.children || [] } catch (e) {}
        for (var i = 0; i < kids.length; i++) {
            var found = findDescendant(kids[i], name)
            if (found !== null) return found
        }
        try {
            if (obj.contentItem !== undefined && obj.contentItem !== null) {
                found = findDescendant(obj.contentItem, name)
                if (found !== null) return found
            }
        } catch (e) {}
        return null
    }

    function initTestCase() {
        var component = Qt.createComponent("Main.qml")
        verify(component.status === Component.Ready,
               "Main.qml failed to load: " + component.errorString())
        // The backend is passed as an initial property so it is set
        // before Component.onCompleted runs loadApps().
        storeWindow = component.createObject(testCase, { "backend": stubBackend })
        verify(storeWindow !== null, "Main.qml failed to create a window")
        storeWindow.show()
        verify(storeWindow.appsLoaded, "apps.json did not load")
    }

    function cleanupTestCase() {
        if (storeWindow !== null)
            storeWindow.destroy()
    }

    function resetView() {
        var field = findChild(storeWindow, "searchField")
        field.text = ""
        storeWindow.currentCategory = "All"
        storeWindow.rebuildVisible()
        storeWindow.selectedPackage = ""
    }

    function test_catalogueLoads() {
        compare(storeWindow.allApps.length, 53)
        verify(storeWindow.allApps.length >= 18, "catalogue has fewer than 18 apps")
        compare(storeWindow.visibleModel.count, 53)
    }

    function test_catalogueCountsBySource() {
        var debian = 0, flatpak = 0, snap = 0
        for (var i = 0; i < storeWindow.allApps.length; i++) {
            if (storeWindow.allApps[i].source === "Debian") debian++
            else if (storeWindow.allApps[i].source === "Flatpak") flatpak++
            else if (storeWindow.allApps[i].source === "Snap") snap++
        }
        compare(debian, 42)
        compare(flatpak, 6)
        compare(snap, 5)
    }

    function test_snapCatalogueEntries() {
        resetView()
        var names = ["Chromium", "Postman", "Slack", "Telegram", "Zoom"]
        for (var i = 0; i < names.length; i++) {
            var found = false
            for (var j = 0; j < storeWindow.allApps.length; j++) {
                var app = storeWindow.allApps[j]
                if (app.name === names[i]) {
                    compare(app.source, "Snap")
                    compare(app.component, "stable")
                    found = true
                }
            }
            verify(found, names[i] + " not found in catalogue")
        }
        // Internet gains Chromium, Slack and Telegram over the old 5.
        storeWindow.currentCategory = "Internet"
        storeWindow.rebuildVisible()
        compare(storeWindow.visibleModel.count, 8)
        resetView()
    }

    function test_categoryFilter() {
        resetView()
        var games = findDescendant(storeWindow, "category-Games")
        verify(games !== null, "Games sidebar item not found")
        mouseClick(games)
        compare(storeWindow.currentCategory, "Games")
        compare(storeWindow.visibleModel.count, 8) // Steam, 0 A.D., SuperTuxKart, Luanti, Wesnoth, OpenTTD, SuperTux, Heroic
        var names = []
        for (var i = 0; i < storeWindow.visibleModel.count; i++)
            names.push(storeWindow.visibleModel.get(i).name)
        verify(names.indexOf("Steam") !== -1)
        verify(names.indexOf("Luanti") !== -1)
        resetView()
    }

    function test_searchFilters() {
        resetView()
        var field = findChild(storeWindow, "searchField")
        verify(field !== null, "search field not found")
        field.text = "vlc"
        compare(storeWindow.visibleModel.count, 1)
        compare(storeWindow.visibleModel.get(0).name, "VLC")
        field.text = "video"
        verify(storeWindow.visibleModel.count >= 2,
               "search for 'video' should match more than one app")
        field.text = "zzzz-no-such-app"
        compare(storeWindow.visibleModel.count, 0)
        resetView()
        compare(storeWindow.visibleModel.count, 53)
    }

    function test_searchAndCategoryCombine() {
        resetView()
        storeWindow.currentCategory = "Media"
        var field = findChild(storeWindow, "searchField")
        field.text = "krita"
        compare(storeWindow.visibleModel.count, 1)
        compare(storeWindow.visibleModel.get(0).name, "Krita")
        resetView()
    }

    function test_installedStateFromBackend() {
        resetView()
        var found = false
        for (var i = 0; i < storeWindow.allApps.length; i++) {
            var app = storeWindow.allApps[i]
            if (app.package === "vlc") {
                verify(app.installed, "vlc should report installed via stub backend")
                compare(app.installedVersion, "3.0.21")
                found = true
            } else if (app.source === "Debian") {
                verify(!app.installed, app.package + " should report not installed")
            }
        }
        verify(found, "vlc not found in catalogue")
    }

    function test_detailView() {
        resetView()
        var field = findChild(storeWindow, "searchField")
        field.text = "firefox"
        compare(storeWindow.visibleModel.count, 1)
        storeWindow.selectAppByVisibleIndex(0)
        var detail = findChild(storeWindow, "detailPanel")
        verify(detail.visible, "detail panel should be visible after selecting an app")
        var name = findChild(storeWindow, "detailName")
        compare(name.text, "Firefox")
        var button = findChild(storeWindow, "installButton")
        verify(button !== null, "install button not found")
        compare(button.text, "Install")
        resetView()
    }

    function test_detailShowsInstalledApp() {
        resetView()
        var field = findChild(storeWindow, "searchField")
        field.text = "vlc"
        storeWindow.selectAppByVisibleIndex(0)
        var button = findChild(storeWindow, "installButton")
        compare(button.text, "Remove")
        resetView()
    }

    function test_installReportsRealResult() {
        // The stub backend cannot install: the button must surface the
        // exact command and the failure instead of claiming success.
        resetView()
        var field = findChild(storeWindow, "searchField")
        field.text = "firefox"
        storeWindow.selectAppByVisibleIndex(0)
        storeWindow.doAction()
        // Installing state first: busy, progress visible, button
        // disabled and labelled, tile/detail state installing.
        verify(storeWindow.busy, "store must be busy while installing")
        var progress = findDescendant(storeWindow, "installProgress")
        verify(progress !== null && progress.visible,
               "progress bar must show while installing")
        var busyButton = findChild(storeWindow, "installButton")
        verify(!busyButton.enabled, "install button must disable while busy")
        compare(busyButton.text, "Installing…")
        verify(storeWindow.selectedAppObj().installing,
               "app must read installing while the task runs")
        stubBackend.taskProgress("action", 45, "Downloading firefox-esr 45%")
        compare(storeWindow.progressPercent, 45)
        verify(storeWindow.statusMessage.indexOf("45%") !== -1,
               "status must show progress percent, got: " + storeWindow.statusMessage)
        // Then the failure lands: error shown, not installed.
        stubBackend.finishStubAction(false, false,
                                     "pkexec is not available in the test run")
        verify(!storeWindow.busy, "busy must clear after failure")
        verify(!storeWindow.selectedAppObj().installing,
               "installing must clear after failure")
        verify(storeWindow.actionLogText.indexOf("pkexec apt install -y firefox-esr") !== -1,
               "detail log must show the exact install command, got: " + storeWindow.actionLogText)
        verify(storeWindow.actionLogText.indexOf("Exit code: -1") !== -1,
               "detail log must show the real exit code")
        var app = storeWindow.selectedAppObj()
        verify(!app.installed, "app must NOT be marked installed after a failed action")
        resetView()
    }

    function test_sourceStatusLines() {
        // The stub reports Flathub not configured and snapd not installed.
        var flathub = findDescendant(storeWindow, "flathubStatusText")
        verify(flathub !== null, "flathub status text not found")
        compare(flathub.text, "Flathub: not configured")
        var snapd = findDescendant(storeWindow, "snapdStatusText")
        verify(snapd !== null, "snapd status text not found")
        compare(snapd.text, "Snap: snapd not installed")
    }

    function test_flathubWarningAndAddButton() {
        resetView()
        var field = findChild(storeWindow, "searchField")
        field.text = "discord"
        compare(storeWindow.visibleModel.count, 1)
        storeWindow.selectAppByVisibleIndex(0)
        var warning = findDescendant(storeWindow, "flathubWarning")
        verify(warning !== null && warning.visible,
               "Flathub warning should show for a Flatpak app when the remote is missing")
        var button = findDescendant(storeWindow, "addFlathubButton")
        verify(button !== null && button.visible, "Add Flathub button should show")
        mouseClick(button)
        verify(storeWindow.busy, "store must be busy while adding Flathub")
        stubBackend.taskFinished("addFlathub", JSON.stringify({
            "command": "pkexec flatpak remote-add --system --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo",
            "exitCode": 0, "stdout": "", "stderr": "", "ok": true,
            "message": "Flathub added." }))
        verify(!storeWindow.busy, "busy must clear after adding Flathub")
        verify(storeWindow.statusMessage.indexOf("Flathub added") !== -1,
               "after adding Flathub the status should say so, got: " + storeWindow.statusMessage)
        resetView()
    }

    function test_snapdWarningAndInstallButton() {
        resetView()
        var field = findChild(storeWindow, "searchField")
        field.text = "chromium"
        compare(storeWindow.visibleModel.count, 1)
        storeWindow.selectAppByVisibleIndex(0)
        var warning = findDescendant(storeWindow, "snapdWarning")
        verify(warning !== null && warning.visible,
               "snapd warning should show for a Snap app when snapd is missing")
        var button = findDescendant(storeWindow, "installSnapdButton")
        verify(button !== null && button.visible, "Install snapd button should show")
        resetView()
    }

    function test_snapInstallCommand() {
        resetView()
        var field = findChild(storeWindow, "searchField")
        field.text = "chromium"
        storeWindow.selectAppByVisibleIndex(0)
        storeWindow.doAction()
        verify(storeWindow.busy, "store must be busy while installing a snap")
        stubBackend.finishStubAction(false, false,
                                     "snapd is not installed in the test run")
        verify(!storeWindow.busy, "busy must clear after snap failure")
        verify(storeWindow.actionLogText.indexOf("pkexec snap install chromium") !== -1,
               "detail log must show the exact snap install command, got: " + storeWindow.actionLogText)
        var app = storeWindow.selectedAppObj()
        verify(!app.installed, "app must NOT be marked installed after a failed action")
        resetView()
    }
    function test_spotifyInstallingThenInstalled() {
        // Adrian's live case: Spotify (Flatpak) installs, and the
        // store must say so — progress while it runs, then
        // Installed state + status when it finishes.
        resetView()
        var field = findChild(storeWindow, "searchField")
        field.text = "spotify"
        compare(storeWindow.visibleModel.count, 1)
        storeWindow.selectAppByVisibleIndex(0)
        compare(storeWindow.selectedAppObj().name, "Spotify")
        verify(!storeWindow.selectedAppObj().installed)
        storeWindow.doAction()
        compare(stubBackend.lastFlatpakId, "com.spotify.Client")
        verify(storeWindow.busy)
        verify(storeWindow.selectedAppObj().installing)
        compare(storeWindow.visibleModel.get(0).installing, true)
        var label = findDescendant(storeWindow, "progressLabel")
        verify(label !== null && label.text.indexOf("Installing Spotify") !== -1,
               "progress label must name the app, got: " + (label ? label.text : "null"))
        stubBackend.taskProgress("action", 72, "Downloading com.spotify.Client 72%")
        compare(storeWindow.progressPercent, 72)
        verify(label.text.indexOf("72%") !== -1,
               "progress label must show percent, got: " + label.text)
        stubBackend.finishStubAction(true, true, "")
        verify(!storeWindow.busy, "busy must clear after install")
        verify(!storeWindow.selectedAppObj().installing)
        verify(storeWindow.selectedAppObj().installed,
               "Spotify must read Installed after a successful install")
        compare(storeWindow.visibleModel.get(0).installed, true)
        compare(storeWindow.statusMessage, "Spotify installed.")
        var button = findChild(storeWindow, "installButton")
        verify(button.enabled, "button must re-enable after install")
        compare(button.text, "Remove")
        verify(storeWindow.actionLogText.indexOf(
                   "flatpak install --system -y --noninteractive flathub com.spotify.Client") !== -1,
               "log must show the exact Spotify command, got: " + storeWindow.actionLogText)
        resetView()
    }
}
