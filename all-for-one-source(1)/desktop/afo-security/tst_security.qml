// tst_security.qml — headless runtime tests for AFO Shield.
//
// Run with:
//   QML_XHR_ALLOW_FILE_READ=1 QML_IMPORT_PATH=<tmp>/AFO-parent \
//     xvfb-run -a qmltestrunner -input tst_security.qml
// The launcher script builds the AFO/Brand import tree the same way;
// see README.md. The stub backend below stands in for the C++
// SecurityBackend so the tests run without touching the real system:
// ClamAV is "installed", the daemon runs, real-time protection is
// off, signatures are 2 days old, and one scan with one threat is
// recorded in history.
//
// Exercises: honest not-installed display, protection status and the
// real-time toggle, signature age display, scan flow with a real
// threat result and quarantine, quarantine list/restore/delete,
// exclusions add/remove, and the firewall placeholder (shown when
// FirewallPanel.qml is absent).
import QtQuick
import QtTest

TestCase {
    id: testCase
    name: "AFOSecurity"
    when: true

    property var stubBackend: QtObject {
        property bool realTimeOn: false
        property var quarantineItems: [
            { "id": "20261210T120000-bad.bin", "name": "bad.bin",
              "originalPath": "/home/user/Downloads/bad.bin",
              "threat": "Win.Test-1", "quarantinedAt": "2026-12-10T12:00:00Z",
              "size": 1234, "origin": "on-access", "writable": true }
        ]
        property var exclusionItems: ["/tmp/skip-me"]

        function checkStatus() {
            return JSON.stringify({
                "clamavInstalled": true, "clamdInstalled": true,
                "freshclamInstalled": true, "clamdscanInstalled": true,
                "clamdActive": true, "clamdUnitState": "active",
                "onAccessActive": realTimeOn,
                "onAccessUnit": "afo-shield-onaccess.service",
                "onAccessUnitState": realTimeOn ? "active" : "inactive",
                "fanotify": "yes",
                "fanotifyDetail": "Kernel fanotify support is present.",
                "prevention": "no", "engineVersion": "1.4.6-test",
                "message": realTimeOn ? "Real-time protection is on."
                                      : "Real-time protection is off." })
        }
        function signatureInfo() {
            return JSON.stringify({
                "available": true, "databaseDir": "/var/lib/clamav",
                "files": [{ "name": "main.cvd", "size": 89072577,
                            "mtime": "2026-12-09T06:28:04Z" },
                          { "name": "daily.cvd", "size": 23445566,
                            "mtime": "2026-12-09T06:28:04Z" }],
                "newestMtime": "2026-12-09T06:28:04Z",
                "ageSeconds": 172800, "ageText": "2 days old",
                "dbVersion": "28208-test", "engineVersion": "1.4.6-test",
                "message": "" })
        }
        function runScan(path) {
            return JSON.stringify({
                "command": "clamdscan --recursive --infected " + path,
                "scanner": "clamdscan", "exitCode": 1,
                "scannedFiles": 12, "infectedFiles": 1,
                "threats": [{ "path": path + "/eicar.txt",
                              "name": "Eicar-Test-Signature" }],
                "durationSeconds": 3, "ok": true, "message": "" })
        }
        function scanHistory() {
            return JSON.stringify({
                "entries": [{ "id": "20261210T120000-1",
                              "startedAt": "2026-12-10T12:00:00Z",
                              "path": "/home/user/Downloads",
                              "scanner": "clamdscan", "scannedFiles": 12,
                              "infectedFiles": 1, "durationSeconds": 3,
                              "exitCode": 1,
                              "threats": [{ "path": "/home/user/Downloads/eicar.txt",
                                            "name": "Eicar-Test-Signature" }] }],
                "message": "" })
        }
        function quarantineList() {
            return JSON.stringify({ "items": quarantineItems, "message": "" })
        }
        function quarantineFile(path, threat) {
            quarantineItems.push({ "id": "20261211T000000-eicar.txt",
                                   "name": "eicar.txt", "originalPath": path,
                                   "threat": threat,
                                   "quarantinedAt": "2026-12-11T00:00:00Z",
                                   "size": 68, "origin": "on-demand",
                                   "writable": true })
            return JSON.stringify({ "ok": true,
                                    "id": "20261211T000000-eicar.txt",
                                    "message": "" })
        }
        function quarantineRestore(id) {
            quarantineItems = quarantineItems.filter(function (item) {
                return item.id !== id
            })
            return JSON.stringify({ "ok": true, "message": "" })
        }
        function quarantineDelete(id) {
            quarantineItems = quarantineItems.filter(function (item) {
                return item.id !== id
            })
            return JSON.stringify({ "ok": true, "message": "" })
        }
        function exclusions() {
            return JSON.stringify({ "exclusions": exclusionItems, "message": "" })
        }
        function setExclusions(list) {
            exclusionItems = list
            return JSON.stringify({ "ok": true, "exclusions": list, "message": "" })
        }
        function setRealTimeProtection(enabled) {
            realTimeOn = enabled
            return JSON.stringify({
                "command": "pkexec systemctl " + (enabled ? "start" : "stop")
                           + " afo-shield-onaccess.service",
                "exitCode": 0, "active": enabled, "ok": true, "message": "" })
        }
        function updateSignatures() {
            return JSON.stringify({ "command": "pkexec freshclam",
                                    "exitCode": 0, "stdout": "daily.cvd updated",
                                    "stderr": "", "ok": true, "message": "" })
        }
        function setPrevention(enabled) {
            return JSON.stringify({ "command": "pkexec afo-shield-set-prevention.sh "
                                               + (enabled ? "yes" : "no"),
                                    "exitCode": 0,
                                    "prevention": enabled ? "yes" : "no",
                                    "ok": true, "message": "" })
        }
        function homeDirectory() { return "/home/user" }
    }

    property var securityWindow: null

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
        // before Component.onCompleted runs refreshAll().
        securityWindow = component.createObject(testCase, { "backend": stubBackend })
        verify(securityWindow !== null, "Main.qml failed to create a window")
        securityWindow.show()
        verify(securityWindow.protection !== null, "protection status did not load")
        verify(securityWindow.signatures !== null, "signature info did not load")
    }

    function cleanupTestCase() {
        if (securityWindow !== null)
            securityWindow.destroy()
    }

    function test_protectionStatusFromBackend() {
        compare(securityWindow.protection.clamdActive, true)
        compare(securityWindow.protection.onAccessActive, false)
        compare(securityWindow.protection.fanotify, "yes")
        compare(securityWindow.protection.engineVersion, "1.4.6-test")
        var title = findDescendant(securityWindow, "protectionTitleText")
        verify(title !== null, "protection title text not found")
        compare(title.text, "Real-time protection off")
    }

    function test_signatureAgeFromBackend() {
        compare(securityWindow.signatures.available, true)
        compare(securityWindow.signatures.dbVersion, "28208-test")
        compare(securityWindow.signatures.ageText, "2 days old")
        var age = findDescendant(securityWindow, "signatureAgeText")
        verify(age !== null, "signature age text not found")
        verify(age.text.indexOf("28208-test") !== -1,
               "signature line must show the database version, got: " + age.text)
        verify(age.text.indexOf("2 days old") !== -1,
               "signature line must show the real age, got: " + age.text)
    }

    function test_lastScanFromHistory() {
        verify(securityWindow.lastScan !== null, "last scan should come from history")
        compare(securityWindow.lastScan.infectedFiles, 1)
        compare(securityWindow.lastScan.scannedFiles, 12)
        var text = findDescendant(securityWindow, "lastScanText")
        verify(text !== null, "last scan text not found")
        verify(text.text.indexOf("/home/user/Downloads") !== -1,
               "last scan line must show the real scanned path, got: " + text.text)
    }

    function test_realTimeToggle() {
        securityWindow.currentTab = "Overview"
        var button = findDescendant(securityWindow, "toggleRealTimeButton")
        verify(button !== null, "real-time toggle button not found")
        compare(button.text, "Turn on real-time protection")
        mouseClick(button)
        verify(securityWindow.protection.onAccessActive,
               "protection must be on after toggling")
        compare(button.text, "Turn off real-time protection")
        var title = findDescendant(securityWindow, "protectionTitleText")
        compare(title.text, "Protected — real-time scanning on")
        // Toggle back so later tests see the off state.
        mouseClick(button)
        verify(!securityWindow.protection.onAccessActive,
               "protection must be off after toggling back")
    }

    function test_scanFlowFindsThreat() {
        securityWindow.currentTab = "Scan"
        wait(50)
        var field = findDescendant(securityWindow, "scanPathField")
        verify(field !== null, "scan path field not found")
        field.text = "/home/user/Downloads"
        var button = findDescendant(securityWindow, "scanButton")
        verify(button !== null, "scan button not found")
        mouseClick(button)
        verify(securityWindow.lastScanResult !== null, "scan produced no result")
        compare(securityWindow.lastScanResult.infectedFiles, 1)
        compare(securityWindow.lastScanResult.scannedFiles, 12)
        var status = findDescendant(securityWindow, "scanStatusText")
        verify(status.text.indexOf("1 infected") !== -1,
               "scan status must show the real infected count, got: " + status.text)
        var log = findDescendant(securityWindow, "scanLog")
        verify(log.text.indexOf("clamdscan --recursive --infected /home/user/Downloads") !== -1,
               "scan log must show the exact command, got: " + log.text)
        verify(log.text.indexOf("Exit code: 1") !== -1,
               "scan log must show the real exit code")
    }

    function test_quarantineThreatFromScan() {
        // Reset the stub to the single seeded item so this test does
        // not depend on the restore/delete test having run (QtTest
        // runs test functions alphabetically).
        testCase.stubBackend.quarantineItems = [
            { "id": "20261210T120000-bad.bin", "name": "bad.bin",
              "originalPath": "/home/user/Downloads/bad.bin",
              "threat": "Win.Test-1", "quarantinedAt": "2026-12-10T12:00:00Z",
              "size": 1234, "origin": "on-access", "writable": true }
        ]
        securityWindow.refreshQuarantine()
        // Run the scan first so a threat row exists.
        securityWindow.currentTab = "Scan"
        wait(50)
        var field = findDescendant(securityWindow, "scanPathField")
        field.text = "/home/user/Downloads"
        var button = findDescendant(securityWindow, "scanButton")
        mouseClick(button)
        compare(securityWindow.lastScanResult.threats.length, 1)
        securityWindow.doQuarantineThreat(0)
        securityWindow.currentTab = "Quarantine"
        verify(securityWindow.statusMessage.indexOf("Quarantined:") !== -1,
               "status must confirm the quarantine, got: " + securityWindow.statusMessage)
        // The stub backend now holds two items (the seeded one plus
        // the quarantined eicar.txt).
        var list = findDescendant(securityWindow, "quarantineListView")
        verify(list !== null, "quarantine list not found")
        compare(list.count, 2)
    }

    function test_quarantineRestoreAndDelete() {
        securityWindow.currentTab = "Quarantine"
        wait(50)
        // Reset the stub to a known two-item quarantine so this test
        // does not depend on the previous test having run.
        testCase.stubBackend.quarantineItems = [
            { "id": "20261210T120000-bad.bin", "name": "bad.bin",
              "originalPath": "/home/user/Downloads/bad.bin",
              "threat": "Win.Test-1", "quarantinedAt": "2026-12-10T12:00:00Z",
              "size": 1234, "origin": "on-access", "writable": true },
            { "id": "20261211T000000-eicar.txt", "name": "eicar.txt",
              "originalPath": "/home/user/Downloads/eicar.txt",
              "threat": "Eicar-Test-Signature",
              "quarantinedAt": "2026-12-11T00:00:00Z",
              "size": 68, "origin": "on-demand", "writable": true }
        ]
        securityWindow.refreshQuarantine()
        var list = findDescendant(securityWindow, "quarantineListView")
        verify(list !== null, "quarantine list not found")
        compare(list.count, 2)
        // Restore the seeded item, then delete the remaining one.
        securityWindow.doQuarantineRestore("20261210T120000-bad.bin")
        verify(securityWindow.statusMessage.indexOf("Restored") !== -1,
               "status must confirm the restore, got: " + securityWindow.statusMessage)
        compare(list.count, 1)
        securityWindow.doQuarantineDelete("20261211T000000-eicar.txt")
        verify(securityWindow.statusMessage.indexOf("Deleted") !== -1,
               "status must confirm the delete, got: " + securityWindow.statusMessage)
        compare(list.count, 0)
    }

    function test_exclusionsAddRemove() {
        securityWindow.currentTab = "Exclusions"
        wait(50)
        securityWindow.refreshExclusions()
        compare(securityWindow.exclusionsList.length, 1)
        var field = findDescendant(securityWindow, "exclusionField")
        verify(field !== null, "exclusion field not found")
        field.text = "/home/user/big-vm-images"
        var button = findDescendant(securityWindow, "addExclusionButton")
        verify(button !== null, "add exclusion button not found")
        mouseClick(button)
        compare(securityWindow.exclusionsList.length, 2)
        verify(securityWindow.exclusionsList.indexOf("/home/user/big-vm-images") !== -1)
        securityWindow.doRemoveExclusion(1)
        compare(securityWindow.exclusionsList.length, 1)
        compare(securityWindow.exclusionsList[0], "/tmp/skip-me")
    }

    function test_firewallPanelLoadsWhenPresent() {
        // FirewallPanel.qml exists in this tree (owned by another
        // worker), so the Firewall tab must load it and hide the
        // placeholder. The stub backend has no firewallStatus(), so
        // the panel must report itself unavailable honestly rather
        // than inventing a firewall state.
        securityWindow.currentTab = "Firewall"
        wait(50)
        verify(securityWindow.firewallPanelAvailable,
               "firewall panel must report available when its file exists")
        var placeholder = findDescendant(securityWindow, "firewallPlaceholder")
        verify(placeholder !== null, "firewall placeholder not found")
        verify(!placeholder.visible, "firewall placeholder must be hidden when the panel loads")
        var loader = findDescendant(securityWindow, "firewallLoader")
        verify(loader !== null, "firewall loader not found")
        verify(loader.active, "firewall loader must be active when the panel file exists")
        verify(loader.item !== null, "firewall panel item must be loaded")
        verify(loader.item.available === false,
               "panel must report unavailable when the backend has no firewallStatus()")
        verify(loader.item.statusLabel() === "Firewall unavailable",
               "panel must say the firewall is unavailable, got: " + loader.item.statusLabel())
    }

    function test_firewallPlaceholderWhenPanelAbsent() {
        // A window pointed at a bogus panel URL must show the
        // clearly marked placeholder instead of the panel.
        var component = Qt.createComponent("Main.qml")
        verify(component.status === Component.Ready)
        var bare = component.createObject(testCase, {
            "backend": stubBackend,
            "firewallPanelUrl": "NoSuchPanel.qml"
        })
        verify(bare !== null)
        bare.show()
        verify(!bare.firewallPanelAvailable,
               "firewall panel must report unavailable for a missing panel file")
        bare.currentTab = "Firewall"
        wait(50)
        var placeholder = findDescendant(bare, "firewallPlaceholder")
        verify(placeholder !== null, "firewall placeholder not found")
        verify(placeholder.visible, "firewall placeholder must be visible")
        var loader = findDescendant(bare, "firewallLoader")
        verify(loader !== null, "firewall loader not found")
        verify(!loader.active, "firewall loader must stay inactive without the panel file")
        bare.destroy()
    }

    function test_noBackendReportsUnknown() {
        // A second window without a backend must say "unknown"
        // instead of inventing a status.
        var component = Qt.createComponent("Main.qml")
        verify(component.status === Component.Ready)
        var bare = component.createObject(testCase, {})
        verify(bare !== null)
        bare.show()
        verify(bare.protection !== null, "protection object must exist even without a backend")
        compare(bare.protection.clamdUnitState, "unknown")
        var title = findDescendant(bare, "protectionTitleText")
        verify(title !== null)
        verify(title.text.indexOf("not installed") !== -1 || title.text.indexOf("unknown") !== -1,
               "title must be honest without a backend, got: " + title.text)
        bare.destroy()
    }
}
