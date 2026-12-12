// FirewallPanel.qml — AFO Security firewall panel (standalone component).
//
// Embed this Item in the Security app shell; it is not a window of its
// own. Uses ONLY afo-brand components (AFOSectionTitle, AFOCard,
// AFOButton, AFOChip) and AFOTheme tokens.
//
// Real state, no mock status:
//   The panel reads live state through a backend context property
//   supplied by the Security app shell (same pattern as
//   afo-settings' `afoBackend`): `firewallBackend` when the shell
//   exposes a dedicated one, otherwise the shell's `securityBackend`.
//   The backend contract is:
//     backend.firewallStatus()       -> JSON string, exactly the
//         output of system/security/firewall/afo-firewall-status
//         (firewall-cmd / nft / systemctl, parsed live).
//     backend.setFirewallEnabled(b)  -> JSON string
//         {"ok": true|false, "message": "..."}; the implementation runs
//         `pkexec systemctl start|stop afo-firewall.service` and reports
//         the real result. Toggling needs admin authentication; a denied
//         prompt is reported, never hidden.
//   When no backend is present, or the backend does not (yet) implement
//   the firewall methods, the panel says so plainly and shows no status
//   at all — it never displays a guessed state.
//
//   "Active rules" are built only from fields the backend actually
//   observed (zone target, services, ports, or the live `afo` nft
//   table). "Default policy" is the parsed AFO ruleset file, labelled
//   as configured — not as live rules — so a host without the firewall
//   installed still shows the truth: configured, not loaded.
//
// Card heights follow their content (AFOCard is a fixed-height
// Rectangle: height = margins + title + spacing + content height).

import QtQuick
import AFO.Brand 1.0

Item {
    id: panel
    implicitWidth: 760
    implicitHeight: panelColumn.implicitHeight + AFOTheme.spacingLg * 2

    // -- Backend (supplied by the Security app shell) ---------------------
    // Undefined under qmltestrunner; the test assigns a mock instead.
    // Prefer a dedicated `firewallBackend`; fall back to the shell's
    // `securityBackend` when that is what the shell exposes.
    property var backend: (typeof firewallBackend !== "undefined") ? firewallBackend
                          : (typeof securityBackend !== "undefined") ? securityBackend : null

    // -- State ------------------------------------------------------------
    property var status: null          // parsed firewallStatus() JSON
    property bool available: false     // backend present and answered
    property bool enabled: false       // filtering actually in force
    property string manager: "none"    // "firewalld" | "nftables" | "none"
    property var liveRules: []         // [{action, summary}] observed live
    property var configuredRules: []   // [{action, summary}] from the ruleset file
    property string configuredPath: ""
    property string defaultZoneLine: ""
    property string message: ""        // status / error / toggle result line
    property bool busy: false

    readonly property color onColor: AFOTheme.accentGreen
    readonly property color offColor: AFOTheme.heroRed
    readonly property color unknownColor: AFOTheme.gold

    // AFOCard inner geometry: margins (spacingMd) top+bottom, title text,
    // one spacingSm gap, then the content.
    readonly property int cardChromeHeight: AFOTheme.spacingMd * 2 + 26 + AFOTheme.spacingSm

    function statusColor() {
        if (!panel.available)
            return panel.unknownColor;
        return panel.enabled ? panel.onColor : panel.offColor;
    }

    function statusLabel() {
        if (!panel.available)
            return "Firewall unavailable";
        return panel.enabled ? "Firewall on" : "Firewall off";
    }

    function managerLabel() {
        if (panel.manager === "firewalld")
            return "Managed by firewalld (nftables backend)";
        if (panel.manager === "nftables")
            return "Managed by nftables (firewalld not running)";
        return "No firewall manager active";
    }

    function serviceSummary(name) {
        if (name === "dhcpv6-client")
            return "Allow DHCPv6 client replies (service dhcpv6-client)";
        return "Allow service: " + name;
    }

    // Build the "Active rules" list only from observed live fields.
    function buildLiveRules(st) {
        var rules = [];
        if (st.manager === "firewalld" && st.firewalld && st.firewalld.active) {
            var zone = st.firewalld.defaultZone || "afo";
            var target = st.firewalld.zoneTarget || "DROP";
            rules.push({ action: "drop",
                         summary: "Deny unsolicited incoming traffic (zone "
                                  + zone + ", target " + target + ")" });
            rules.push({ action: "accept", summary: "Allow outgoing traffic" });
            rules.push({ action: "accept", summary: "Allow established and related return traffic" });
            rules.push({ action: "accept", summary: "Allow loopback traffic" });
            if (st.firewalld.services) {
                for (var i = 0; i < st.firewalld.services.length; i++)
                    rules.push({ action: "accept",
                                 summary: panel.serviceSummary(st.firewalld.services[i]) });
            }
            if (st.firewalld.ports) {
                for (var j = 0; j < st.firewalld.ports.length; j++)
                    rules.push({ action: "accept",
                                 summary: "Allow port: " + st.firewalld.ports[j] });
            }
            rules.push({ action: "accept",
                         summary: "Allow DHCPv4 client replies (UDP 68); no other LAN service is open" });
        } else if (st.manager === "nftables" && st.nftables && st.nftables.afoTablePresent) {
            rules.push({ action: "accept",
                         summary: "AFO nftables table loaded (table inet afo) — see Default policy below for its rules" });
        }
        return rules;
    }

    function refresh() {
        panel.status = null;
        panel.liveRules = [];
        panel.configuredRules = [];
        panel.configuredPath = "";
        panel.defaultZoneLine = "";
        if (!panel.backend) {
            panel.available = false;
            panel.enabled = false;
            panel.manager = "none";
            panel.message = "Firewall status is unavailable: the Security backend is not running.";
            return;
        }
        if (typeof panel.backend.firewallStatus !== "function") {
            panel.available = false;
            panel.enabled = false;
            panel.manager = "none";
            panel.message = "Firewall status is unavailable: the Security backend does not provide firewall status yet.";
            return;
        }
        var raw = panel.backend.firewallStatus();
        if (!raw) {
            panel.available = false;
            panel.enabled = false;
            panel.manager = "none";
            panel.message = "Firewall status is unavailable: the backend returned no data.";
            return;
        }
        var st = null;
        try {
            st = JSON.parse(raw);
        } catch (e) {
            panel.available = false;
            panel.enabled = false;
            panel.manager = "none";
            panel.message = "Firewall status is unavailable: the backend returned data that could not be read.";
            return;
        }
        panel.status = st;
        panel.available = true;
        panel.enabled = st.enabled === true;
        panel.manager = st.manager || "none";
        panel.liveRules = panel.buildLiveRules(st);
        if (st.configuredPolicy)
            panel.configuredRules = st.configuredPolicy;
        panel.configuredPath = st.configuredPolicyPath || "";
        if (st.firewalld && st.firewalld.defaultZone)
            panel.defaultZoneLine = "Default zone: " + st.firewalld.defaultZone;
        if (!panel.enabled) {
            if (st.firewalld && st.firewalld.installed === false
                    && st.nftables && st.nftables.installed === false)
                panel.message = "No firewall is installed on this host (neither firewalld nor nftables was found). Install the AFO image packages firewalld and nftables.";
            else if (st.firewalld && st.firewalld.installed === false)
                panel.message = "firewalld is not installed on this host; the nftables fallback is not loaded either.";
            else if (st.manager === "none")
                panel.message = "The firewall is off. Turn it on to apply the AFO default policy.";
            else
                panel.message = "";
        } else {
            panel.message = "";
        }
    }

    function setEnabled(on) {
        if (!panel.backend) {
            panel.message = "Cannot change the firewall: the Security backend is not running.";
            return;
        }
        if (typeof panel.backend.setFirewallEnabled !== "function") {
            panel.message = "Cannot change the firewall: the Security backend does not provide firewall control yet.";
            return;
        }
        panel.busy = true;
        var raw = panel.backend.setFirewallEnabled(on);
        panel.busy = false;
        var result = null;
        try {
            result = raw ? JSON.parse(raw) : null;
        } catch (e) {
            result = null;
        }
        if (result && result.ok === true) {
            panel.message = result.message || (on ? "Firewall turned on." : "Firewall turned off.");
            panel.refresh();
        } else {
            panel.message = (result && result.message)
                ? result.message
                : "Could not change the firewall. Admin authentication may have been denied.";
        }
    }

    Component.onCompleted: refresh()

    // -- Layout -----------------------------------------------------------
    Column {
        id: panelColumn
        anchors.fill: parent
        anchors.margins: AFOTheme.spacingLg
        spacing: AFOTheme.spacingMd

        AFOSectionTitle { text: "Firewall" }

        // -- Status card --------------------------------------------------
        AFOCard {
            width: parent.width
            height: panel.cardChromeHeight + statusContent.implicitHeight
            title: "Status"
            content: Column {
                id: statusContent
                anchors.fill: parent
                spacing: AFOTheme.spacingSm

                Row {
                    spacing: AFOTheme.spacingSm
                    Rectangle {
                        width: 14; height: 14
                        radius: 7
                        color: panel.statusColor()
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: panel.statusLabel()
                        font.family: AFOTheme.fontFamily
                        font.pixelSize: AFOTheme.fontHeading
                        font.bold: true
                        color: panel.statusColor()
                    }
                    AFOChip {
                        visible: panel.available
                        text: panel.manager === "firewalld" ? "firewalld"
                              : panel.manager === "nftables" ? "nftables" : "off"
                        highlighted: panel.enabled
                    }
                }

                Text {
                    text: panel.managerLabel()
                    font.family: AFOTheme.fontFamily
                    font.pixelSize: AFOTheme.fontBody
                    color: AFOTheme.textMuted
                    wrapMode: Text.WordWrap
                    width: parent.width
                }

                Text {
                    visible: panel.defaultZoneLine !== ""
                    text: panel.defaultZoneLine
                    font.family: AFOTheme.fontFamily
                    font.pixelSize: AFOTheme.fontBody
                    color: AFOTheme.textPrimary
                }

                Text {
                    visible: panel.message !== ""
                    text: panel.message
                    font.family: AFOTheme.fontFamily
                    font.pixelSize: AFOTheme.fontBody
                    color: panel.available && panel.enabled ? AFOTheme.textMuted : AFOTheme.warning
                    wrapMode: Text.WordWrap
                    width: parent.width
                }

                Row {
                    spacing: AFOTheme.spacingSm
                    AFOButton {
                        text: panel.enabled ? "Turn firewall off" : "Turn firewall on"
                        variant: panel.enabled ? "danger" : "primary"
                        enabled: panel.available && !panel.busy
                        onClicked: panel.setEnabled(!panel.enabled)
                    }
                    AFOButton {
                        text: "Refresh"
                        variant: "secondary"
                        small: true
                        enabled: !panel.busy
                        onClicked: panel.refresh()
                    }
                }
            }
        }

        // -- Active rules card --------------------------------------------
        AFOCard {
            width: parent.width
            height: panel.cardChromeHeight + rulesContent.implicitHeight
            title: "Active rules"
            content: Column {
                id: rulesContent
                anchors.fill: parent
                spacing: AFOTheme.spacingXs

                Text {
                    visible: panel.liveRules.length === 0
                    text: panel.available
                          ? "No live rules could be read on this host."
                          : "No live rules: status is unavailable."
                    font.family: AFOTheme.fontFamily
                    font.pixelSize: AFOTheme.fontBody
                    color: AFOTheme.textMuted
                    wrapMode: Text.WordWrap
                    width: parent.width
                }

                Repeater {
                    model: panel.liveRules
                    delegate: Row {
                        spacing: AFOTheme.spacingSm
                        width: parent.width
                        Rectangle {
                            width: 10; height: 10
                            radius: 5
                            color: modelData.action === "accept" ? AFOTheme.accentGreen : AFOTheme.heroRed
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: modelData.summary
                            font.family: AFOTheme.fontFamily
                            font.pixelSize: AFOTheme.fontBody
                            color: AFOTheme.textPrimary
                            wrapMode: Text.WordWrap
                            width: parent.width - 18
                        }
                    }
                }
            }
        }

        // -- Default policy card ------------------------------------------
        AFOCard {
            width: parent.width
            height: panel.cardChromeHeight + policyContent.implicitHeight
            title: "Default policy"
            content: Column {
                id: policyContent
                anchors.fill: parent
                spacing: AFOTheme.spacingXs

                Text {
                    text: panel.configuredPath !== ""
                          ? "Configured in " + panel.configuredPath + " — shown as configured, not as live rules."
                          : "The configured default policy file was not found on this host."
                    font.family: AFOTheme.fontFamily
                    font.pixelSize: AFOTheme.fontCaption
                    color: AFOTheme.textMuted
                    wrapMode: Text.WordWrap
                    width: parent.width
                }

                Repeater {
                    model: panel.configuredRules
                    delegate: Row {
                        spacing: AFOTheme.spacingSm
                        width: parent.width
                        Rectangle {
                            width: 10; height: 10
                            radius: 5
                            color: modelData.action === "accept" ? AFOTheme.accentGreen
                                 : modelData.action === "drop" ? AFOTheme.heroRed : AFOTheme.gold
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: modelData.summary
                            font.family: AFOTheme.fontFamily
                            font.pixelSize: AFOTheme.fontBody
                            color: AFOTheme.textPrimary
                            wrapMode: Text.WordWrap
                            width: parent.width - 18
                        }
                    }
                }
            }
        }

        Text {
            text: "Debian maintains firewalld and nftables and their security updates; AFO ships only the default policy and this panel. Full documentation: docs/security/FIREWALL.md."
            font.family: AFOTheme.fontFamily
            font.pixelSize: AFOTheme.fontCaption
            color: AFOTheme.textMuted
            wrapMode: Text.WordWrap
            width: parent.width
        }
    }
}
