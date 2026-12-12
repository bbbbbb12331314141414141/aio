// tst_firewall.qml — qmltestrunner checks for the Firewall panel.
//
// Run from the repo root (stage the brand import first):
//   mkdir -p /tmp/afo-qml-imports/AFO
//   ln -sfn "$PWD/desktop/afo-brand" /tmp/afo-qml-imports/AFO/Brand
//   xvfb-run /usr/lib/qt6/bin/qmltestrunner -import /tmp/afo-qml-imports \
//       -input system/security/firewall/tests/tst_firewall.qml
//
// The panel's real backend is the Security app shell's `firewallBackend`
// context property, which is absent under qmltestrunner, so the panel
// loads with its honest "unavailable" state and the test assigns a mock
// backend before exercising the on/off/rule behaviour. The mock stands
// in for the backend plumbing only; it never stands in for production
// status — the panel itself contains no mock state.

import QtQuick
import QtTest
import AFO.Brand 1.0

TestCase {
    id: testCase
    name: "AfoFirewallPanel"
    when: true

    // Mock of the Security shell's firewallBackend context property.
    QtObject {
        id: mockBackend
        property string statusJson: ""
        property int toggleCalls: 0
        property var lastToggle: null
        property string toggleResult: '{"ok": true, "message": "ok"}'

        function firewallStatus() { return statusJson; }
        function setFirewallEnabled(on) {
            toggleCalls++;
            lastToggle = on;
            return toggleResult;
        }
    }

    function statusOff() {
        return JSON.stringify({
            enabled: false, manager: "none",
            firewalld: { installed: true, active: false, state: "not running",
                         defaultZone: "afo", zoneTarget: "DROP",
                         services: ["dhcpv6-client"], ports: [] },
            nftables: { installed: true, rulesetLoaded: false, afoTablePresent: false },
            services: { "afo-firewall": "inactive" },
            configuredPolicy: [
                { action: "drop", summary: "Drop all input traffic by default" },
                { action: "accept", summary: "Allow loopback traffic" }
            ],
            configuredPolicyPath: "/etc/nftables/afo.nft",
            error: null
        });
    }

    function statusOn() {
        return JSON.stringify({
            enabled: true, manager: "firewalld",
            firewalld: { installed: true, active: true, state: "running",
                         defaultZone: "afo", zoneTarget: "DROP",
                         services: ["dhcpv6-client"], ports: [] },
            nftables: { installed: true, rulesetLoaded: true, afoTablePresent: false },
            services: { "afo-firewall": "active" },
            configuredPolicy: [
                { action: "drop", summary: "Drop all input traffic by default" }
            ],
            configuredPolicyPath: "/etc/nftables/afo.nft",
            error: null
        });
    }

    function createPanel() {
        var comp = Qt.createComponent("../../../../desktop/afo-security/FirewallPanel.qml");
        verify(comp.status === Component.Ready, "FirewallPanel.qml failed to load: " + comp.errorString());
        var obj = comp.createObject(testCase);
        verify(obj !== null, "FirewallPanel.qml failed to instantiate");
        return obj;
    }

    function test_loadsWithoutBackendAndReportsUnavailable() {
        var obj = createPanel();
        // No backend under qmltestrunner: honest "unavailable", no status.
        verify(obj.backend === null, "backend should be null under qmltestrunner");
        compare(obj.available, false);
        compare(obj.enabled, false);
        compare(obj.statusLabel(), "Firewall unavailable");
        compare(obj.liveRules.length, 0);
        verify(obj.message.indexOf("backend is not running") !== -1,
               "unavailable message should name the missing backend: " + obj.message);
    }

    function test_offStateShowsOffAndConfiguredPolicy() {
        var obj = createPanel();
        obj.backend = mockBackend;
        mockBackend.statusJson = statusOff();
        obj.refresh();
        compare(obj.available, true);
        compare(obj.enabled, false);
        compare(obj.manager, "none");
        compare(obj.statusLabel(), "Firewall off");
        compare(obj.defaultZoneLine, "Default zone: afo");
        compare(obj.liveRules.length, 0);
        compare(obj.configuredRules.length, 2);
        compare(obj.configuredPath, "/etc/nftables/afo.nft");
        verify(obj.message.indexOf("off") !== -1, "off state should say the firewall is off: " + obj.message);
    }

    function test_onStateShowsOnAndLiveRules() {
        var obj = createPanel();
        obj.backend = mockBackend;
        mockBackend.statusJson = statusOn();
        obj.refresh();
        compare(obj.available, true);
        compare(obj.enabled, true);
        compare(obj.manager, "firewalld");
        compare(obj.statusLabel(), "Firewall on");
        compare(obj.managerLabel(), "Managed by firewalld (nftables backend)");
        verify(obj.liveRules.length >= 5, "live rules should list the zone policy, got " + obj.liveRules.length);
        var summaries = "";
        for (var i = 0; i < obj.liveRules.length; i++)
            summaries += obj.liveRules[i].summary + "\n";
        verify(summaries.indexOf("Deny unsolicited incoming traffic") !== -1, summaries);
        verify(summaries.indexOf("DHCPv6 client replies") !== -1, summaries);
        verify(summaries.indexOf("DHCPv4 client replies") !== -1, summaries);
    }

    function test_toggleCallsBackendAndRefreshes() {
        var obj = createPanel();
        obj.backend = mockBackend;
        mockBackend.statusJson = statusOff();
        mockBackend.toggleCalls = 0;
        mockBackend.toggleResult = '{"ok": true, "message": "Firewall turned on."}';
        obj.refresh();
        compare(obj.enabled, false);
        obj.setEnabled(true);
        compare(mockBackend.toggleCalls, 1);
        compare(mockBackend.lastToggle, true);
        // The mock still returns the "off" status, so the panel stays off:
        // setEnabled reports what the backend said after refresh, it does
        // not assume the toggle worked.
        compare(obj.enabled, false);
        verify(obj.message.indexOf("off") !== -1,
               "after refresh the panel must report the backend's answer: " + obj.message);
    }

    function test_toggleFailureIsReported() {
        var obj = createPanel();
        obj.backend = mockBackend;
        mockBackend.statusJson = statusOff();
        mockBackend.toggleResult = '{"ok": false, "message": "Admin authentication was denied."}';
        obj.refresh();
        obj.setEnabled(true);
        compare(obj.enabled, false);
        verify(obj.message.indexOf("denied") !== -1, "denied toggle should be reported: " + obj.message);
    }

    function test_backendWithoutFirewallMethodsReportsHonestly() {
        var obj = createPanel();
        // A backend that exists but implements no firewall methods
        // (e.g. the Security shell's securityBackend before its firewall
        // methods land): the panel must say so, not crash, not guess.
        obj.backend = Qt.createQmlObject("import QtQuick; QtObject { }", testCase);
        obj.refresh();
        compare(obj.available, false);
        compare(obj.enabled, false);
        verify(obj.message.indexOf("does not provide firewall status yet") !== -1, obj.message);
        obj.setEnabled(true);
        verify(obj.message.indexOf("does not provide firewall control yet") !== -1, obj.message);
    }

    function test_notInstalledStateIsHonest() {
        var obj = createPanel();
        obj.backend = mockBackend;
        mockBackend.statusJson = JSON.stringify({
            enabled: false, manager: "none",
            firewalld: { installed: false, active: false, state: "not installed",
                         defaultZone: null, zoneTarget: null, services: [], ports: [],
                         error: "firewall-cmd not found" },
            nftables: { installed: false, rulesetLoaded: false, afoTablePresent: false,
                        error: "nft not found" },
            services: {},
            configuredPolicy: null,
            configuredPolicyPath: "/etc/nftables/afo.nft",
            error: null
        });
        obj.refresh();
        compare(obj.available, true);
        compare(obj.enabled, false);
        compare(obj.configuredRules.length, 0);
        verify(obj.message.indexOf("No firewall is installed") !== -1, obj.message);
    }
}
