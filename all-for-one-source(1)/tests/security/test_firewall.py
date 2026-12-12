"""Tests for the AFO firewall (system/security/firewall).

Run only this component's tests with:
    python3 -m unittest discover -s tests/security -v

What is covered:
  * the nftables default policy contents (deny incoming, allow outgoing
    and established, loopback, ICMPv6 essentials, DHCP replies only,
    no open service port, forward drop)
  * ruleset syntax: `nft --check` when the host allows it, plus a
    structural parser check that always runs (the sandbox/CI host may
    lack netlink permission, in which case nft reports "Operation not
    permitted" and the test records that as an environment skip, not a
    pass of an unchecked file)
  * the firewalld `afo` zone XML (target DROP, dhcpv6-client only,
    DHCPv4 rich rule, nothing else open)
  * the AFO systemd unit and apply script (shell syntax, start/stop,
    mutual exclusion with nftables.service)
  * the afo-firewall-status helper (valid JSON, configured-policy
    parsing, honest reporting on a host without firewalld)
  * the documentation records the manifest state and package versions
"""

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FW = ROOT / "system/security/firewall"
RULESET = FW / "afo.nft"
ZONE = FW / "zones" / "afo.xml"
UNIT = FW / "afo-firewall.service"
APPLY = FW / "afo-firewall-apply"
STATUS = FW / "afo-firewall-status"
PANEL = ROOT / "desktop/afo-security/FirewallPanel.qml"
DOC = ROOT / "docs/security/FIREWALL.md"


def check_braces(text):
    """Structural check: balanced braces and no unterminated table/chain."""
    depth = 0
    for lineno, line in enumerate(text.splitlines(), 1):
        stripped = line.split("#", 1)[0]
        depth += stripped.count("{") - stripped.count("}")
        if depth < 0:
            return False, f"line {lineno}: closing brace without opener"
    if depth != 0:
        return False, f"unbalanced braces (depth {depth} at end of file)"
    return True, ""


class RulesetContentTests(unittest.TestCase):
    def setUp(self):
        self.text = RULESET.read_text(encoding="utf-8")

    def test_table_and_chains_exist(self):
        self.assertIn("table inet afo", self.text)
        for chain in ("input", "forward", "output"):
            self.assertIn(f"chain {chain}", self.text)

    def test_input_policy_is_drop(self):
        chain = re.search(r"chain input \{([^}]*)\}", self.text, re.S)
        self.assertIsNotNone(chain)
        self.assertIn("policy drop", chain.group(1))

    def test_output_policy_is_accept(self):
        chain = re.search(r"chain output \{([^}]*)\}", self.text, re.S)
        self.assertIsNotNone(chain)
        self.assertIn("policy accept", chain.group(1))

    def test_forward_policy_is_drop(self):
        chain = re.search(r"chain forward \{([^}]*)\}", self.text, re.S)
        self.assertIsNotNone(chain)
        self.assertIn("policy drop", chain.group(1))

    def test_loopback_and_established_allowed(self):
        self.assertIn('iif "lo" accept', self.text)
        self.assertIn("ct state established,related accept", self.text)
        self.assertIn("ct state invalid drop", self.text)

    def test_icmpv6_essentials_only(self):
        match = re.search(r"icmpv6 type \{([^}]*)\} accept", self.text)
        self.assertIsNotNone(match, "no icmpv6 accept rule found")
        types = {t.strip() for t in match.group(1).split(",")}
        for needed in (
            "nd-router-solicit", "nd-router-advert",
            "nd-neighbor-solicit", "nd-neighbor-advert",
            "destination-unreachable", "packet-too-big",
            "time-exceeded", "parameter-problem",
        ):
            self.assertIn(needed, types)
        # Unsolicited ping must not be allowed.
        self.assertNotIn("echo-request", types)
        self.assertNotIn("echo-reply", types)

    def test_dhcp_client_replies_only(self):
        self.assertIn("udp sport 67 udp dport 68 accept", self.text)
        self.assertIn("udp sport 547 udp dport 546 accept", self.text)

    def test_no_service_port_open(self):
        # No inbound accept for a listening service port (ssh, http, ...).
        for port in ("22", "80", "443", "631", "5353", "445", "139"):
            self.assertNotRegex(
                self.text, rf"dport {port} accept",
                f"port {port} must not be open by default",
            )

    def test_drop_logging_is_rate_limited(self):
        self.assertRegex(self.text, r"limit rate \d+/minute log prefix")

    def test_every_allowance_is_documented(self):
        # Each accept rule line must have a preceding comment line.
        lines = self.text.splitlines()
        for i, line in enumerate(lines):
            # Standalone accept actions (not `policy accept` declarations).
            if line.strip().endswith("accept"):
                context = "\n".join(lines[max(0, i - 3):i])
                self.assertIn("#", context, f"accept rule without comment: {line!r}")


class RulesetSyntaxTests(unittest.TestCase):
    def test_structural_parse(self):
        text = RULESET.read_text(encoding="utf-8")
        ok, why = check_braces(text)
        self.assertTrue(ok, why)
        # Each chain declares type, hook and policy on one line.
        for chain in ("input", "forward", "output"):
            self.assertRegex(
                text,
                rf"chain {chain} \{{[^;]*type filter hook {chain} priority filter; policy (drop|accept);",
                f"chain {chain} lacks a type/hook/policy declaration",
            )

    def test_nft_check_when_possible(self):
        """`nft --check` is authoritative; skip only on netlink denial."""
        nft = shutil.which("nft")
        if nft is None:
            self.skipTest("nft is not installed on this host")
        result = subprocess.run(
            [nft, "--check", "-f", str(RULESET)],
            text=True, capture_output=True, check=False,
        )
        if result.returncode != 0:
            combined = result.stdout + result.stderr
            if "Operation not permitted" in combined:
                self.skipTest(
                    "nft --check cannot open netlink on this host "
                    "(sandbox/CI without privileges); structural check "
                    "above is authoritative here"
                )
            self.fail(f"nft --check rejected the ruleset:\n{combined}")


class ZoneTests(unittest.TestCase):
    def setUp(self):
        self.root = ET.parse(ZONE).getroot()

    def test_zone_target_is_drop(self):
        self.assertEqual(self.root.tag, "zone")
        self.assertEqual(self.root.get("target"), "DROP")

    def test_only_dhcpv6_client_service(self):
        services = [s.get("name") for s in self.root.findall("service")]
        self.assertEqual(services, ["dhcpv6-client"])

    def test_dhcpv4_rich_rule(self):
        rules = self.root.findall("rule")
        self.assertEqual(len(rules), 1, "exactly one rich rule is expected")
        rule = rules[0]
        self.assertEqual(rule.get("family"), "ipv4")
        port = rule.find("port")
        self.assertIsNotNone(port)
        self.assertEqual(port.get("port"), "68")
        self.assertEqual(port.get("protocol"), "udp")
        self.assertIsNotNone(rule.find("accept"))

    def test_no_other_ports_or_services(self):
        self.assertEqual(self.root.findall("port"), [])
        self.assertEqual(self.root.findall("forward-port"), [])
        self.assertEqual(self.root.findall("masquerade"), [])


class UnitAndScriptTests(unittest.TestCase):
    def test_unit_file(self):
        text = UNIT.read_text(encoding="utf-8")
        self.assertIn("ExecStart=/usr/libexec/afo-firewall-apply start", text)
        self.assertIn("ExecStop=/usr/libexec/afo-firewall-apply stop", text)
        self.assertIn("WantedBy=multi-user.target", text)
        self.assertIn("Conflicts=nftables.service", text)
        self.assertIn("Type=oneshot", text)
        self.assertIn("RemainAfterExit=yes", text)

    def test_apply_script_shell_syntax(self):
        result = subprocess.run(
            ["sh", "-n", str(APPLY)], text=True, capture_output=True, check=False
        )
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_apply_script_covers_both_paths(self):
        text = APPLY.read_text(encoding="utf-8")
        self.assertIn("firewall-cmd --set-default-zone", text)
        self.assertIn("nft -f", text)
        self.assertIn("nft flush ruleset", text)
        self.assertIn('case "${1:-start}"', text)

    def test_apply_script_is_executable(self):
        self.assertTrue(os.access(APPLY, os.X_OK), "afo-firewall-apply must be executable")

    def test_set_default_zone_not_combined_with_other_options(self):
        # Regression (live boot test, ISO ffd832e7): the apply script ran
        # `firewall-cmd --set-default-zone=afo --permanent`, and
        # firewall-cmd exited 2 ("Can't use stand-alone options with
        # other options"), leaving the interface in the stock public
        # zone. --set-default-zone is stand-alone and already
        # persistent; it must be the only option on its invocation.
        for path in (APPLY, STATUS):
            for line in path.read_text(encoding="utf-8").splitlines():
                code = line.split("#", 1)[0]
                if "--set-default-zone" in code:
                    self.assertNotIn(
                        "--permanent", code,
                        f"{path.name}: stand-alone option combined: {line!r}",
                    )
        # The status helper's only combined invocation is the
        # documented --list-all --zone=<zone> selector form.
        status = STATUS.read_text(encoding="utf-8")
        self.assertIn('"--list-all", f"--zone={zone}"', status)
        self.assertNotIn('"--permanent"', status)

    def test_apply_against_fake_firewall_cmd(self):
        # Behavioural regression test: a fake firewall-cmd that rejects
        # stand-alone options combined with others exactly like the real
        # one (exit 2), starts with default zone "public", and records
        # every invocation. The old script fails this; the fixed script
        # must set the default zone once, reload once, and be a no-op
        # (idempotent) on the second run.
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            state = tmp / "default-zone"
            state.write_text("public\n", encoding="utf-8")
            log = tmp / "argv.log"
            fake_fw = tmp / "firewall-cmd"
            fake_fw.write_text(
                "#!/bin/sh\n"
                f'echo "$@" >> "{log}"\n'
                'case " $* " in\n'
                '  *" --set-default-zone="*)\n'
                '    if [ "$#" -ne 1 ]; then\n'
                "      echo \"Can't use stand-alone options with other options\" >&2\n"
                "      exit 2\n"
                "    fi\n"
                f'    printf "%s\\n" "${{1#--set-default-zone=}}" > "{state}"\n'
                "    ;;\n"
                '  *" --get-default-zone "*)\n'
                f'    cat "{state}"\n'
                "    ;;\n"
                "esac\n"
                "exit 0\n",
                encoding="utf-8",
            )
            fake_systemctl = tmp / "systemctl"
            fake_systemctl.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
            for fake in (fake_fw, fake_systemctl):
                fake.chmod(0o755)
            env = dict(os.environ)
            env["PATH"] = f"{tmp}{os.pathsep}{env.get('PATH', '')}"

            for run_no in (1, 2):
                result = subprocess.run(
                    ["sh", str(APPLY), "start"],
                    text=True, capture_output=True, check=False, env=env,
                )
                self.assertEqual(
                    result.returncode, 0,
                    f"run {run_no} failed: {result.stdout}{result.stderr}",
                )
                self.assertIn("default zone is afo", result.stdout)

            self.assertEqual(state.read_text(encoding="utf-8").strip(), "afo")
            invocations = log.read_text(encoding="utf-8").splitlines()
            self.assertEqual(
                [i for i in invocations if "--set-default-zone" in i],
                ["--set-default-zone=afo"],
                "default zone must be set exactly once, stand-alone",
            )
            self.assertEqual(invocations.count("--reload"), 1)


class StatusHelperTests(unittest.TestCase):
    def run_helper(self, *args):
        result = subprocess.run(
            [sys.executable, str(STATUS), *args],
            text=True, capture_output=True, check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout)

    def test_reports_real_state_as_json(self):
        report = self.run_helper("--ruleset", str(RULESET))
        for key in (
            "enabled", "manager", "firewalld", "nftables",
            "services", "configuredPolicy", "configuredPolicyPath", "error",
        ):
            self.assertIn(key, report)
        self.assertIsInstance(report["enabled"], bool)
        self.assertIn(report["manager"], ("firewalld", "nftables", "none"))

    def test_configured_policy_parsed_from_ruleset(self):
        report = self.run_helper("--ruleset", str(RULESET))
        policy = report["configuredPolicy"]
        self.assertIsNotNone(policy)
        summaries = [entry["summary"] for entry in policy]
        self.assertIn("Allow loopback traffic", summaries)
        self.assertIn("Allow established and related return traffic", summaries)
        self.assertIn("Allow DHCPv4 client replies (UDP 68)", summaries)
        self.assertIn("Allow DHCPv6 client replies (UDP 546)", summaries)
        self.assertTrue(
            any("Drop all input traffic by default" in s for s in summaries)
        )
        self.assertTrue(
            any("Allow all output traffic by default" in s for s in summaries)
        )

    def test_missing_ruleset_is_reported_not_crashed(self):
        report = self.run_helper("--ruleset", "/nonexistent/afo.nft")
        self.assertIsNone(report["configuredPolicy"])

    def test_honest_on_host_without_firewalld(self):
        # This host has no firewalld; the helper must say so, not claim on.
        if shutil.which("firewall-cmd") is not None:
            self.skipTest("firewalld is installed on this host")
        report = self.run_helper("--ruleset", str(RULESET))
        self.assertFalse(report["firewalld"]["installed"])
        self.assertFalse(report["enabled"])
        self.assertEqual(report["manager"], "none")


class PanelAndDocTests(unittest.TestCase):
    def test_panel_uses_brand_and_backend_contract(self):
        text = PANEL.read_text(encoding="utf-8")
        self.assertIn("import AFO.Brand 1.0", text)
        self.assertIn("firewallBackend", text)
        self.assertIn("securityBackend", text)
        self.assertIn("firewallStatus()", text)
        self.assertIn("setFirewallEnabled(", text)
        self.assertIn("Firewall unavailable", text)
        self.assertIn("does not provide firewall status yet", text)

    def test_panel_never_claims_mock_status(self):
        text = PANEL.read_text(encoding="utf-8")
        # The header comment mentions the test mock; strip comments and
        # check the actual panel code and user-visible strings.
        code = "\n".join(
            line for line in text.splitlines()
            if not line.strip().startswith("//")
        )
        self.assertNotIn("mock", code.lower())

    def test_doc_records_manifest_state_and_versions(self):
        text = DOC.read_text(encoding="utf-8")
        self.assertIn("firewalld", text)
        self.assertIn("nftables", text)
        self.assertIn("2.3.1-1+deb13u1", text)
        self.assertIn("1.1.3-1", text)
        self.assertIn("services.list.chroot", text)
        self.assertIn("afo-firewall.service", text)


if __name__ == "__main__":
    unittest.main(verbosity=2)
