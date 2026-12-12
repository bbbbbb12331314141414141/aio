// Main.qml — AFO Shield: antivirus for All For One (ClamAV).
//
// Original AFO app (not a ClamTk fork). Uses only afo-brand components
// and the AFOTheme singleton. Every status on screen comes from the
// `securityBackend` context property (a C++ QObject backed by systemctl,
// the real freshclam database files, and real clamscan/clamdscan runs;
// see src/SecurityBackend.cpp). When no backend is present (e.g. under
// qmltestrunner) every value reads "unknown" and actions show the exact
// command to run instead of pretending to do anything.
//
// Honest limits, also shown in the Overview tab: ClamAV on-access
// scanning is not as deeply integrated as Windows Defender, it needs
// kernel fanotify support, and scanning can slow file access down.
// Signature-based detection only catches known threats.
import QtQuick
import QtQuick.Controls
import AFO.Brand 1.0

ApplicationWindow {
    id: root
    width: 1100
    height: 700
    visible: true
    title: qsTr("AFO Shield")
    color: AFOTheme.navyDark

    // Backend supplied by the C++ launcher as context property
    // `securityBackend`; null when the app runs without it.
    property var backend: (typeof securityBackend !== "undefined") ? securityBackend : null

    property string currentTab: "Overview"
    property var tabs: ["Overview", "Scan", "Quarantine", "Exclusions", "Firewall"]

    // Protection state, from backend.checkStatus(). Null until the
    // first refresh.
    property var protection: null
    // Signature state, from backend.signatureInfo().
    property var signatures: null
    // Last scan, from backend.scanHistory() (newest entry or null).
    property var lastScan: null
    property string statusMessage: qsTr("Loading protection status…")
    property string scanLogText: ""
    property string scanPath: ""
    property bool scanning: false
    // Scan results of the most recent run (null until a scan runs).
    property var lastScanResult: null
    property var exclusionsList: []

    ListModel { id: threatModel }
    ListModel { id: quarantineModel }
    ListModel { id: exclusionModel }

    // -- Firewall panel -----------------------------------------------------
    // FirewallPanel.qml is owned by another AFO worker. If it exists
    // next to this file when the app starts, it is loaded as the
    // Firewall tab; otherwise a clearly marked placeholder is shown.
    // firewallPanelUrl is a property (not a literal) so tests can
    // exercise the missing-panel case with a bogus URL.
    property string firewallPanelUrl: "FirewallPanel.qml"
    property var firewallComponent: null
    property bool firewallPanelAvailable: false

    function loadFirewallPanel() {
        var component = Qt.createComponent(root.firewallPanelUrl)
        if (component.status === Component.Ready) {
            root.firewallComponent = component
            root.firewallPanelAvailable = true
        } else {
            root.firewallPanelAvailable = false
        }
    }

    // -- Refresh ------------------------------------------------------------
    function refreshAll() {
        refreshProtection()
        refreshSignatures()
        refreshHistory()
        refreshQuarantine()
        refreshExclusions()
    }

    function refreshProtection() {
        if (root.backend === null) {
            root.protection = { "clamavInstalled": false, "clamdInstalled": false,
                                "freshclamInstalled": false, "clamdscanInstalled": false,
                                "clamdActive": false, "clamdUnitState": "unknown",
                                "onAccessActive": false, "onAccessUnit": "",
                                "onAccessUnitState": "unknown",
                                "fanotify": "unknown",
                                "fanotifyDetail": qsTr("No security backend in this session."),
                                "prevention": "unknown", "engineVersion": "",
                                "message": qsTr("No security backend in this session — status is unknown.") }
            root.statusMessage = qsTr("No security backend in this session.")
            return
        }
        try {
            root.protection = JSON.parse(root.backend.checkStatus())
            root.statusMessage = root.protection.message || ""
        } catch (e) {
            root.protection = null
            root.statusMessage = qsTr("Backend error: ") + e
        }
    }

    function refreshSignatures() {
        if (root.backend === null) {
            root.signatures = { "available": false, "databaseDir": "",
                                "files": [], "newestMtime": "", "ageSeconds": -1,
                                "ageText": qsTr("unknown"), "dbVersion": "",
                                "engineVersion": "",
                                "message": qsTr("No security backend in this session.") }
            return
        }
        try {
            root.signatures = JSON.parse(root.backend.signatureInfo())
        } catch (e) {
            root.signatures = null
        }
    }

    function refreshHistory() {
        if (root.backend === null) {
            root.lastScan = null
            return
        }
        try {
            var history = JSON.parse(root.backend.scanHistory())
            root.lastScan = (history.entries && history.entries.length > 0)
                ? history.entries[0] : null
        } catch (e) {
            root.lastScan = null
        }
    }

    function refreshQuarantine() {
        quarantineModel.clear()
        if (root.backend === null)
            return
        try {
            var result = JSON.parse(root.backend.quarantineList())
            for (var i = 0; i < result.items.length; i++) {
                var item = result.items[i]
                quarantineModel.append({
                    "id": item.id, "name": item.name,
                    "originalPath": item.originalPath || "",
                    "threat": item.threat || qsTr("unknown threat"),
                    "quarantinedAt": item.quarantinedAt || "",
                    "size": item.size || 0,
                    "origin": item.origin || "",
                    "writable": item.writable === true
                })
            }
        } catch (e) {
            root.statusMessage = qsTr("Could not read quarantine: ") + e
        }
    }

    function refreshExclusions() {
        exclusionModel.clear()
        root.exclusionsList = []
        if (root.backend === null)
            return
        try {
            var result = JSON.parse(root.backend.exclusions())
            root.exclusionsList = result.exclusions || []
            for (var i = 0; i < root.exclusionsList.length; i++)
                exclusionModel.append({ "path": root.exclusionsList[i] })
        } catch (e) {
            root.statusMessage = qsTr("Could not read exclusions: ") + e
        }
    }

    // -- Actions ------------------------------------------------------------
    function doToggleRealTime() {
        if (root.backend === null || root.protection === null) return
        var enable = !root.protection.onAccessActive
        root.statusMessage = enable ? qsTr("Starting real-time protection…")
                                    : qsTr("Stopping real-time protection…")
        var result = null
        try {
            result = JSON.parse(root.backend.setRealTimeProtection(enable))
        } catch (e) {
            result = { "ok": false, "message": qsTr("Backend error: ") + e,
                       "command": "", "exitCode": -1, "active": root.protection.onAccessActive }
        }
        root.refreshProtection()
        root.statusMessage = result.ok
            ? (enable ? qsTr("Real-time protection is on.")
                      : qsTr("Real-time protection is off."))
            : (qsTr("Could not change real-time protection — ") + (result.message || ""))
        root.scanLogText = qsTr("Command: ") + (result.command || "") + "\n"
            + qsTr("Exit code: ") + result.exitCode + "\n"
            + (result.message || "")
    }

    function doUpdateSignatures() {
        if (root.backend === null) return
        root.statusMessage = qsTr("Updating signatures… (this downloads the latest database)")
        var result = null
        try {
            result = JSON.parse(root.backend.updateSignatures())
        } catch (e) {
            result = { "ok": false, "message": qsTr("Backend error: ") + e,
                       "command": "pkexec freshclam", "exitCode": -1,
                       "stdout": "", "stderr": "" }
        }
        var log = qsTr("Command: ") + result.command + "\n"
                + qsTr("Exit code: ") + result.exitCode + "\n"
        if (result.stdout) log += result.stdout + "\n"
        if (result.stderr) log += result.stderr + "\n"
        if (result.message) log += result.message + "\n"
        root.scanLogText = log
        root.refreshSignatures()
        root.statusMessage = result.ok
            ? qsTr("Signatures updated.")
            : qsTr("Signature update did not complete — see the log.")
    }

    function doTogglePrevention() {
        if (root.backend === null || root.protection === null) return
        var enable = root.protection.prevention !== "yes"
        root.statusMessage = qsTr("Changing prevention mode…")
        var result = null
        try {
            result = JSON.parse(root.backend.setPrevention(enable))
        } catch (e) {
            result = { "ok": false, "message": qsTr("Backend error: ") + e,
                       "command": "", "exitCode": -1, "prevention": root.protection.prevention }
        }
        root.refreshProtection()
        root.statusMessage = result.ok
            ? (enable ? qsTr("Prevention mode on: file access is blocked until scanned.")
                      : qsTr("Prevention mode off: threats are detected and quarantined on write."))
            : (qsTr("Could not change prevention mode — ") + (result.message || ""))
    }

    function doScan() {
        if (root.backend === null) {
            root.scanLogText = qsTr("No security backend in this session.\nRun in a terminal:\nclamscan --recursive --infected ") + root.scanPath
            root.statusMessage = qsTr("Scan backend unavailable — the exact command is shown below.")
            return
        }
        if (root.scanPath === "") {
            root.statusMessage = qsTr("Enter a path to scan first.")
            return
        }
        root.scanning = true
        root.statusMessage = qsTr("Scanning ") + root.scanPath + qsTr("… (the window may not repaint until the scan finishes)")
        root.scanLogText = ""
        threatModel.clear()
        var result = null
        try {
            result = JSON.parse(root.backend.runScan(root.scanPath))
        } catch (e) {
            result = { "ok": false, "message": qsTr("Backend error: ") + e,
                       "command": "clamscan --recursive --infected " + root.scanPath,
                       "scanner": "", "exitCode": -1, "scannedFiles": 0,
                       "infectedFiles": 0, "threats": [], "durationSeconds": 0 }
        }
        root.scanning = false
        root.lastScanResult = result
        for (var i = 0; i < result.threats.length; i++) {
            threatModel.append({ "path": result.threats[i].path,
                                 "name": result.threats[i].name,
                                 "quarantined": false })
        }
        var log = qsTr("Command: ") + result.command + "\n"
                + qsTr("Scanner: ") + result.scanner + "\n"
                + qsTr("Exit code: ") + result.exitCode + "\n"
                + qsTr("Scanned files: ") + result.scannedFiles + "\n"
                + qsTr("Infected files: ") + result.infectedFiles + "\n"
                + qsTr("Duration: ") + result.durationSeconds + qsTr(" s") + "\n"
        if (result.message) log += result.message + "\n"
        root.scanLogText = log
        root.refreshHistory()
        root.statusMessage = !result.ok
            ? qsTr("Scan did not complete — see the log.")
            : (result.infectedFiles > 0
               ? qsTr("Scan finished: ") + result.infectedFiles + qsTr(" infected file(s) found.")
               : qsTr("Scan finished: no threats found in ") + result.scannedFiles + qsTr(" files."))
    }

    function doQuarantineThreat(index) {
        if (root.backend === null) return
        var threat = threatModel.get(index)
        var result = null
        try {
            result = JSON.parse(root.backend.quarantineFile(threat.path, threat.name))
        } catch (e) {
            result = { "ok": false, "message": qsTr("Backend error: ") + e, "id": "" }
        }
        if (result.ok) {
            threatModel.setProperty(index, "quarantined", true)
            root.refreshQuarantine()
            root.statusMessage = qsTr("Quarantined: ") + threat.path
        } else {
            root.statusMessage = qsTr("Could not quarantine — ") + (result.message || "")
        }
    }

    function doQuarantineRestore(id) {
        if (root.backend === null) return
        var result = null
        try {
            result = JSON.parse(root.backend.quarantineRestore(id))
        } catch (e) {
            result = { "ok": false, "message": qsTr("Backend error: ") + e }
        }
        root.refreshQuarantine()
        root.statusMessage = result.ok
            ? qsTr("Restored from quarantine.")
            : (qsTr("Could not restore — ") + (result.message || ""))
    }

    function doQuarantineDelete(id) {
        if (root.backend === null) return
        var result = null
        try {
            result = JSON.parse(root.backend.quarantineDelete(id))
        } catch (e) {
            result = { "ok": false, "message": qsTr("Backend error: ") + e }
        }
        root.refreshQuarantine()
        root.statusMessage = result.ok
            ? qsTr("Deleted from quarantine.")
            : (qsTr("Could not delete — ") + (result.message || ""))
    }

    function doAddExclusion(path) {
        if (root.backend === null || path === "") return
        var list = root.exclusionsList.slice()
        if (list.indexOf(path) === -1)
            list.push(path)
        var result = null
        try {
            result = JSON.parse(root.backend.setExclusions(list))
        } catch (e) {
            result = { "ok": false, "message": qsTr("Backend error: ") + e }
        }
        root.refreshExclusions()
        root.statusMessage = result.ok
            ? qsTr("Exclusion added (applies to on-demand scans).")
            : (qsTr("Could not add exclusion — ") + (result.message || ""))
    }

    function doRemoveExclusion(index) {
        if (root.backend === null) return
        var list = root.exclusionsList.slice()
        list.splice(index, 1)
        var result = null
        try {
            result = JSON.parse(root.backend.setExclusions(list))
        } catch (e) {
            result = { "ok": false, "message": qsTr("Backend error: ") + e }
        }
        root.refreshExclusions()
        root.statusMessage = result.ok
            ? qsTr("Exclusion removed.")
            : (qsTr("Could not remove exclusion — ") + (result.message || ""))
    }

    function protectionTitle() {
        if (root.protection === null)
            return qsTr("Status unknown")
        if (!root.protection.clamavInstalled && !root.protection.clamdInstalled)
            return qsTr("ClamAV not installed")
        if (!root.protection.clamdActive)
            return qsTr("Scanner daemon not running")
        if (root.protection.onAccessActive)
            return qsTr("Protected — real-time scanning on")
        return qsTr("Real-time protection off")
    }

    function protectionColor() {
        if (root.protection === null)
            return AFOTheme.gold
        if (!root.protection.clamavInstalled && !root.protection.clamdInstalled)
            return AFOTheme.heroRed
        if (root.protection.onAccessActive)
            return AFOTheme.accentGreen
        return AFOTheme.gold
    }

    Component.onCompleted: {
        if (root.backend !== null && root.backend.homeDirectory) {
            try { root.scanPath = root.backend.homeDirectory() } catch (e) {}
        }
        root.loadFirewallPanel()
        root.refreshAll()
    }

    // -- Header ------------------------------------------------------------
    AFOHeader {
        id: header
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        title: qsTr("AFO Shield")
        subtitle: qsTr("Antivirus for All For One — ClamAV")
        showSearch: false
    }

    // -- Body: sidebar + tab content ---------------------------------------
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
                    text: qsTr("Security")
                }

                Repeater {
                    model: root.tabs
                    delegate: AFOSidebarItem {
                        objectName: "tab-" + modelData
                        width: sidebar.width - AFOTheme.spacingMd
                        text: modelData
                        iconSource: Qt.resolvedUrl("../afo-brand/assets/icon-settings.svg")
                        selected: root.currentTab === modelData
                        onClicked: root.currentTab = modelData
                    }
                }

                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: root.protection === null
                          ? qsTr("Status: checking…")
                          : root.protectionTitle()
                    font.family: AFOTheme.fontFamily
                    font.pixelSize: AFOTheme.fontCaption
                    font.bold: true
                    color: root.protectionColor()
                }
                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: root.signatures === null
                          ? qsTr("Signatures: checking…")
                          : (root.signatures.available
                             ? qsTr("Signatures: ") + root.signatures.ageText
                             : qsTr("Signatures: not installed"))
                    font.family: AFOTheme.fontFamily
                    font.pixelSize: AFOTheme.fontCaption
                    color: AFOTheme.textMuted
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
            id: contentArea
            width: body.width - sidebar.width
            height: body.height

            ScrollView {
                id: contentScroll
                anchors.fill: parent
                clip: true

                Column {
                    id: contentColumn
                    width: contentArea.width - AFOTheme.spacingMd * 2 - 14
                    spacing: AFOTheme.spacingMd
                    anchors.margins: AFOTheme.spacingMd

                    // ===== Overview tab =====
                    Item {
                        width: parent.width
                        height: overviewColumn.height
                        visible: root.currentTab === "Overview"

                        Column {
                            id: overviewColumn
                            width: parent.width
                            spacing: AFOTheme.spacingMd

                            AFOCard {
                                width: parent.width
                                height: 70 + protectionContent.implicitHeight
                                title: qsTr("Protection status")

                                content: Column {
                                    id: protectionContent
                                    spacing: AFOTheme.spacingSm
                                    width: parent.width

                                    Text {
                                        id: protectionTitleText
                                        objectName: "protectionTitleText"
                                        width: parent.width
                                        text: root.protectionTitle()
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontHeading
                                        font.bold: true
                                        color: root.protectionColor()
                                        wrapMode: Text.WordWrap
                                    }
                                    Text {
                                        id: protectionMessageText
                                        objectName: "protectionMessageText"
                                        width: parent.width
                                        text: root.protection === null ? "" : root.protection.message
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontBody
                                        color: AFOTheme.textPrimary
                                        wrapMode: Text.WordWrap
                                    }
                                    Row {
                                        spacing: AFOTheme.spacingSm
                                        AFOButton {
                                            id: toggleRealTimeButton
                                            objectName: "toggleRealTimeButton"
                                            text: (root.protection !== null && root.protection.onAccessActive)
                                                  ? qsTr("Turn off real-time protection")
                                                  : qsTr("Turn on real-time protection")
                                            variant: (root.protection !== null && root.protection.onAccessActive)
                                                     ? "danger" : "primary"
                                            enabled: root.backend !== null && root.protection !== null
                                                     && root.protection.onAccessUnitState !== "missing"
                                            onClicked: root.doToggleRealTime()
                                        }
                                        AFOButton {
                                            text: qsTr("Refresh")
                                            variant: "secondary"
                                            small: true
                                            onClicked: root.refreshAll()
                                        }
                                    }
                                }
                            }

                            AFOCard {
                                width: parent.width
                                height: 70 + signaturesContent.implicitHeight
                                title: qsTr("Signatures")

                                content: Column {
                                    id: signaturesContent
                                    spacing: AFOTheme.spacingSm
                                    width: parent.width

                                    Text {
                                        id: signatureAgeText
                                        objectName: "signatureAgeText"
                                        width: parent.width
                                        text: root.signatures === null
                                              ? qsTr("Checking…")
                                              : (root.signatures.available
                                                 ? qsTr("Database version ") + root.signatures.dbVersion
                                                   + qsTr(" — ") + root.signatures.ageText
                                                   + (root.signatures.newestMtime !== ""
                                                      ? qsTr(" (") + root.signatures.newestMtime + ")"
                                                      : "")
                                                 : qsTr("No signature database installed"))
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontBody
                                        font.bold: true
                                        color: root.signatures !== null && root.signatures.available
                                               ? AFOTheme.textPrimary : AFOTheme.gold
                                        wrapMode: Text.WordWrap
                                    }
                                    Text {
                                        width: parent.width
                                        text: root.signatures === null
                                              ? ""
                                              : (root.signatures.available
                                                 ? qsTr("Database directory: ") + root.signatures.databaseDir
                                                   + qsTr(" — ") + root.signatures.files.length + qsTr(" database file(s)")
                                                 : root.signatures.message)
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontCaption
                                        color: AFOTheme.textMuted
                                        wrapMode: Text.WordWrap
                                    }
                                    AFOButton {
                                        id: updateSignaturesButton
                                        objectName: "updateSignaturesButton"
                                        text: qsTr("Update signatures now")
                                        variant: "secondary"
                                        small: true
                                        enabled: root.backend !== null
                                        onClicked: root.doUpdateSignatures()
                                    }
                                }
                            }

                            AFOCard {
                                width: parent.width
                                height: 70 + lastScanContent.implicitHeight
                                title: qsTr("Last scan")

                                content: Column {
                                    id: lastScanContent
                                    spacing: AFOTheme.spacingSm
                                    width: parent.width

                                    Text {
                                        id: lastScanText
                                        objectName: "lastScanText"
                                        width: parent.width
                                        text: root.lastScan === null
                                              ? qsTr("No scans have been run yet.")
                                              : qsTr("Scanned ") + root.lastScan.path
                                                + qsTr(" — ") + root.lastScan.scannedFiles + qsTr(" files, ")
                                                + root.lastScan.infectedFiles + qsTr(" infected")
                                                + qsTr(" (") + root.lastScan.startedAt + ")"
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontBody
                                        color: AFOTheme.textPrimary
                                        wrapMode: Text.WordWrap
                                    }
                                    AFOButton {
                                        text: qsTr("Go to Scan")
                                        variant: "ghost"
                                        small: true
                                        onClicked: root.currentTab = "Scan"
                                    }
                                }
                            }

                            AFOCard {
                                width: parent.width
                                height: 70 + engineContent.implicitHeight
                                title: qsTr("Engine and on-access details")

                                content: Column {
                                    id: engineContent
                                    spacing: AFOTheme.spacingXs
                                    width: parent.width

                                    Text {
                                        width: parent.width
                                        text: qsTr("Engine: ") + (root.protection === null || root.protection.engineVersion === ""
                                              ? qsTr("unknown (ClamAV not installed or not on PATH)")
                                              : "ClamAV " + root.protection.engineVersion)
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontBody
                                        color: AFOTheme.textPrimary
                                        wrapMode: Text.WordWrap
                                    }
                                    Text {
                                        width: parent.width
                                        text: qsTr("Scanner daemon (clamav-daemon): ")
                                              + (root.protection === null ? qsTr("unknown") : root.protection.clamdUnitState)
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontBody
                                        color: AFOTheme.textPrimary
                                        wrapMode: Text.WordWrap
                                    }
                                    Text {
                                        width: parent.width
                                        text: qsTr("On-access unit: ")
                                              + (root.protection === null || root.protection.onAccessUnit === ""
                                                 ? qsTr("none installed")
                                                 : root.protection.onAccessUnit + " (" + root.protection.onAccessUnitState + ")")
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontBody
                                        color: AFOTheme.textPrimary
                                        wrapMode: Text.WordWrap
                                    }
                                    Text {
                                        width: parent.width
                                        text: qsTr("fanotify: ")
                                              + (root.protection === null ? qsTr("unknown") : root.protection.fanotify)
                                              + (root.protection !== null && root.protection.fanotifyDetail !== ""
                                                 ? " — " + root.protection.fanotifyDetail : "")
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontCaption
                                        color: AFOTheme.textMuted
                                        wrapMode: Text.WordWrap
                                    }
                                    Row {
                                        spacing: AFOTheme.spacingSm
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: qsTr("Prevention mode: ")
                                                  + (root.protection === null ? qsTr("unknown")
                                                     : (root.protection.prevention === "yes" ? qsTr("on") : qsTr("off")))
                                            font.family: AFOTheme.fontFamily
                                            font.pixelSize: AFOTheme.fontBody
                                            color: AFOTheme.textPrimary
                                        }
                                        AFOButton {
                                            id: togglePreventionButton
                                            objectName: "togglePreventionButton"
                                            text: (root.protection !== null && root.protection.prevention === "yes")
                                                  ? qsTr("Turn prevention off") : qsTr("Turn prevention on")
                                            variant: "secondary"
                                            small: true
                                            enabled: root.backend !== null && root.protection !== null
                                                     && root.protection.prevention !== "unknown"
                                            onClicked: root.doTogglePrevention()
                                        }
                                    }
                                    Text {
                                        width: parent.width
                                        text: qsTr("Prevention blocks access to a file until it is scanned. It is off by default: it can noticeably slow down everyday file access.")
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontCaption
                                        color: AFOTheme.textMuted
                                        wrapMode: Text.WordWrap
                                    }
                                }
                            }

                            AFOCard {
                                width: parent.width
                                height: 70 + limitsText.implicitHeight
                                title: qsTr("What AFO Shield can and cannot do")

                                content: Text {
                                    id: limitsText
                                    width: parent.width
                                    text: qsTr("AFO Shield is ClamAV with an AFO front end. It scans files against a signature database of known threats, watches your home directory for new and changed files, and quarantines what it finds. It is not as deeply integrated as Windows Defender: it cannot scan inside a running process's memory, it relies on signature updates to know about new threats, and on-access scanning needs kernel fanotify support. Keep signatures updated and treat any detection as a reason to investigate, not as a guarantee.")
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontBody
                                    color: AFOTheme.textPrimary
                                    wrapMode: Text.WordWrap
                                }
                            }
                        }
                    }

                    // ===== Scan tab =====
                    Item {
                        width: parent.width
                        height: scanColumn.height
                        visible: root.currentTab === "Scan"

                        Column {
                            id: scanColumn
                            width: parent.width
                            spacing: AFOTheme.spacingMd

                            AFOCard {
                                width: parent.width
                                height: 70 + scanContent.implicitHeight
                                title: qsTr("On-demand scan")

                                content: Column {
                                    id: scanContent
                                    spacing: AFOTheme.spacingSm
                                    width: parent.width

                                    Text {
                                        width: parent.width
                                        text: qsTr("Scans a folder with the real scanner (clamdscan when the daemon is running, otherwise clamscan). Results and the exact command are shown below, and the run is saved to scan history.")
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontCaption
                                        color: AFOTheme.textMuted
                                        wrapMode: Text.WordWrap
                                    }
                                    Row {
                                        spacing: AFOTheme.spacingSm
                                        width: parent.width

                                        TextField {
                                            id: scanPathField
                                            objectName: "scanPathField"
                                            width: parent.width - 320
                                            text: root.scanPath
                                            placeholderText: qsTr("/home/username — absolute path to scan")
                                            color: AFOTheme.textPrimary
                                            background: Rectangle {
                                                color: AFOTheme.navyLight
                                                radius: AFOTheme.radiusMd
                                                border.width: 1
                                                border.color: AFOTheme.navyBorder
                                            }
                                            onTextChanged: root.scanPath = text
                                        }
                                        AFOButton {
                                            id: scanButton
                                            objectName: "scanButton"
                                            text: root.scanning ? qsTr("Scanning…") : qsTr("Scan this path")
                                            variant: "primary"
                                            enabled: !root.scanning && root.backend !== null
                                            onClicked: root.doScan()
                                        }
                                        AFOButton {
                                            text: qsTr("Scan home")
                                            variant: "secondary"
                                            small: true
                                            enabled: !root.scanning && root.backend !== null
                                            onClicked: {
                                                if (root.backend !== null && root.backend.homeDirectory) {
                                                    try { root.scanPath = root.backend.homeDirectory() } catch (e) {}
                                                }
                                                root.doScan()
                                            }
                                        }
                                    }
                                    Text {
                                        id: scanStatusText
                                        objectName: "scanStatusText"
                                        width: parent.width
                                        text: root.lastScanResult === null
                                              ? qsTr("No scan run yet in this session.")
                                              : (root.lastScanResult.ok
                                                 ? qsTr("Last scan: ") + root.lastScanResult.scannedFiles
                                                   + qsTr(" files, ") + root.lastScanResult.infectedFiles
                                                   + qsTr(" infected, ") + root.lastScanResult.durationSeconds + qsTr(" s")
                                                 : qsTr("Last scan did not complete."))
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontBody
                                        font.bold: true
                                        color: root.lastScanResult !== null && root.lastScanResult.infectedFiles > 0
                                               ? AFOTheme.heroRed : AFOTheme.textPrimary
                                        wrapMode: Text.WordWrap
                                    }
                                }
                            }

                            AFOCard {
                                width: parent.width
                                height: 70 + threatsContent.implicitHeight
                                title: qsTr("Threats found")

                                content: Column {
                                    id: threatsContent
                                    spacing: AFOTheme.spacingSm
                                    width: parent.width

                                    Text {
                                        visible: threatModel.count === 0
                                        width: parent.width
                                        text: qsTr("No threats in the most recent scan.")
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontBody
                                        color: AFOTheme.textMuted
                                    }
                                    ListView {
                                        id: threatList
                                        objectName: "threatList"
                                        width: parent.width
                                        height: 140
                                        clip: true
                                        model: threatModel
                                        delegate: Row {
                                            width: threatList.width
                                            spacing: AFOTheme.spacingSm

                                            Text {
                                                width: parent.width - 180
                                                text: model.name + " — " + model.path
                                                font.family: AFOTheme.fontFamily
                                                font.pixelSize: AFOTheme.fontBody
                                                color: AFOTheme.heroRed
                                                elide: Text.ElideRight
                                            }
                                            AFOButton {
                                                text: model.quarantined ? qsTr("Quarantined") : qsTr("Quarantine")
                                                variant: "danger"
                                                small: true
                                                enabled: !model.quarantined
                                                onClicked: root.doQuarantineThreat(index)
                                            }
                                        }
                                    }
                                }
                            }

                            AFOCard {
                                width: parent.width
                                height: 180
                                title: qsTr("Scan log")
                                showTitle: true

                                content: Text {
                                    id: scanLog
                                    objectName: "scanLog"
                                    width: parent.width
                                    height: parent.height
                                    clip: true
                                    text: root.scanLogText
                                    font.family: "DejaVu Sans Mono, monospace"
                                    font.pixelSize: AFOTheme.fontCaption
                                    color: AFOTheme.textMuted
                                    wrapMode: Text.WrapAnywhere
                                }
                            }
                        }
                    }

                    // ===== Quarantine tab =====
                    Item {
                        width: parent.width
                        height: quarantineColumn.height
                        visible: root.currentTab === "Quarantine"

                        Column {
                            id: quarantineColumn
                            width: parent.width
                            spacing: AFOTheme.spacingMd

                            AFOCard {
                                width: parent.width
                                height: 70 + quarantineContent.implicitHeight
                                title: qsTr("Quarantine")

                                content: Column {
                                    id: quarantineContent
                                    spacing: AFOTheme.spacingSm
                                    width: parent.width

                                    Text {
                                        width: parent.width
                                        text: qsTr("Quarantined files are isolated and cannot run. On-demand detections go to your user quarantine; on-access detections go to the system quarantine (/var/lib/afo-shield/quarantine). Restore returns a file to where it came from; Delete removes it permanently.")
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontCaption
                                        color: AFOTheme.textMuted
                                        wrapMode: Text.WordWrap
                                    }
                                    Text {
                                        visible: quarantineModel.count === 0
                                        width: parent.width
                                        text: qsTr("Quarantine is empty.")
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontBody
                                        color: AFOTheme.textMuted
                                    }
                                    ListView {
                                        id: quarantineListView
                                        objectName: "quarantineListView"
                                        width: parent.width
                                        height: 280
                                        clip: true
                                        model: quarantineModel
                                        delegate: Column {
                                            width: quarantineListView.width
                                            spacing: 2

                                            Text {
                                                width: parent.width
                                                text: model.name + " — " + model.threat
                                                font.family: AFOTheme.fontFamily
                                                font.pixelSize: AFOTheme.fontBody
                                                font.bold: true
                                                color: AFOTheme.textPrimary
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                width: parent.width
                                                text: qsTr("Was: ") + model.originalPath
                                                      + qsTr(" · ") + model.origin
                                                      + qsTr(" · ") + model.quarantinedAt
                                                font.family: AFOTheme.fontFamily
                                                font.pixelSize: AFOTheme.fontCaption
                                                color: AFOTheme.textMuted
                                                elide: Text.ElideRight
                                            }
                                            Row {
                                                spacing: AFOTheme.spacingSm
                                                AFOButton {
                                                    text: qsTr("Restore")
                                                    variant: "secondary"
                                                    small: true
                                                    enabled: model.writable
                                                    onClicked: root.doQuarantineRestore(model.id)
                                                }
                                                AFOButton {
                                                    text: qsTr("Delete")
                                                    variant: "danger"
                                                    small: true
                                                    enabled: model.writable
                                                    onClicked: root.doQuarantineDelete(model.id)
                                                }
                                                Text {
                                                    visible: !model.writable
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: qsTr("Needs administrator rights to change.")
                                                    font.family: AFOTheme.fontFamily
                                                    font.pixelSize: AFOTheme.fontCaption
                                                    color: AFOTheme.gold
                                                }
                                            }
                                            Rectangle {
                                                width: parent.width
                                                height: 1
                                                color: AFOTheme.navyBorder
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ===== Exclusions tab =====
                    Item {
                        width: parent.width
                        height: exclusionsColumn.height
                        visible: root.currentTab === "Exclusions"

                        Column {
                            id: exclusionsColumn
                            width: parent.width
                            spacing: AFOTheme.spacingMd

                            AFOCard {
                                width: parent.width
                                height: 70 + exclusionsContent.implicitHeight
                                title: qsTr("Scan exclusions")

                                content: Column {
                                    id: exclusionsContent
                                    spacing: AFOTheme.spacingSm
                                    width: parent.width

                                    Text {
                                        width: parent.width
                                        text: qsTr("Excluded paths are skipped by on-demand scans. Exclusions do not apply to on-access scanning — those paths are set in clamd.conf (OnAccessExcludePath) and need administrator rights to change. Only exclude paths you trust.")
                                        font.family: AFOTheme.fontFamily
                                        font.pixelSize: AFOTheme.fontCaption
                                        color: AFOTheme.textMuted
                                        wrapMode: Text.WordWrap
                                    }
                                    Row {
                                        spacing: AFOTheme.spacingSm
                                        width: parent.width

                                        TextField {
                                            id: exclusionField
                                            objectName: "exclusionField"
                                            width: parent.width - 180
                                            placeholderText: qsTr("/absolute/path/to/exclude")
                                            color: AFOTheme.textPrimary
                                            background: Rectangle {
                                                color: AFOTheme.navyLight
                                                radius: AFOTheme.radiusMd
                                                border.width: 1
                                                border.color: AFOTheme.navyBorder
                                            }
                                        }
                                        AFOButton {
                                            id: addExclusionButton
                                            objectName: "addExclusionButton"
                                            text: qsTr("Add exclusion")
                                            variant: "primary"
                                            small: true
                                            enabled: root.backend !== null
                                            onClicked: {
                                                root.doAddExclusion(exclusionField.text)
                                                exclusionField.text = ""
                                            }
                                        }
                                    }
                                    ListView {
                                        id: exclusionListView
                                        objectName: "exclusionListView"
                                        width: parent.width
                                        height: 240
                                        clip: true
                                        model: exclusionModel
                                        delegate: Row {
                                            width: exclusionListView.width
                                            spacing: AFOTheme.spacingSm

                                            Text {
                                                width: parent.width - 120
                                                text: model.path
                                                font.family: AFOTheme.fontFamily
                                                font.pixelSize: AFOTheme.fontBody
                                                color: AFOTheme.textPrimary
                                                elide: Text.ElideRight
                                            }
                                            AFOButton {
                                                text: qsTr("Remove")
                                                variant: "ghost"
                                                small: true
                                                onClicked: root.doRemoveExclusion(index)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ===== Firewall tab =====
                    Item {
                        width: parent.width
                        height: firewallColumn.height
                        visible: root.currentTab === "Firewall"

                        Column {
                            id: firewallColumn
                            width: parent.width
                            spacing: AFOTheme.spacingMd

                            // The firewall panel is a separate component
                            // owned by another AFO worker. When its file
                            // (FirewallPanel.qml) exists next to Main.qml
                            // it is loaded here; otherwise the placeholder
                            // below is shown. The Loader binds to
                            // firewallPanelAvailable, which is set by
                            // loadFirewallPanel() in Component.onCompleted.
                            Loader {
                                id: firewallLoader
                                objectName: "firewallLoader"
                                width: parent.width
                                active: root.firewallPanelAvailable
                                sourceComponent: root.firewallComponent
                                visible: root.firewallPanelAvailable
                            }

                            AFOCard {
                                id: firewallPlaceholder
                                objectName: "firewallPlaceholder"
                                visible: !root.firewallPanelAvailable
                                width: parent.width
                                height: 70 + firewallPlaceholderText.implicitHeight
                                title: qsTr("Firewall")

                                content: Text {
                                    id: firewallPlaceholderText
                                    width: parent.width
                                    text: qsTr("Firewall controls live here (FirewallPanel.qml), built by a separate AFO worker. The panel file was not present when this app was built, so this placeholder is shown instead. AFO Shield's antivirus protection above is unaffected.")
                                    font.family: AFOTheme.fontFamily
                                    font.pixelSize: AFOTheme.fontBody
                                    color: AFOTheme.textMuted
                                    wrapMode: Text.WordWrap
                                }
                            }
                        }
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
            width: parent.width - 32
            text: root.statusMessage
            font.family: AFOTheme.fontFamily
            font.pixelSize: AFOTheme.fontCaption
            color: AFOTheme.textMuted
            elide: Text.ElideRight
        }
    }
}
