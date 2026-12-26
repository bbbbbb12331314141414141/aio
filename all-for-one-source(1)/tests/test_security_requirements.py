"""Config-level tests for Adrian's 2026-12-12 security requirements."""
import json
import re
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
INC = ROOT / "build/common/includes.chroot"


class SecurityRequirementsTests(unittest.TestCase):
    def test_security_md_reporting_and_secrets(self):
        s = (ROOT / "SECURITY.md").read_text()
        self.assertIn("private vulnerability", s.lower())
        # Adrian enabled GitHub native private vulnerability reporting
        # 2026-12-12; a security@ address remains optional, none invented.
        self.assertIn("enabled by Adrian", s)
        self.assertIn("none exists yet", s)
        self.assertIn("Never commit private signing keys", s)

    def test_key_rotation_doc_no_custom_apt_repo(self):
        s = (ROOT / "docs/security/KEY_ROTATION.md").read_text()
        self.assertIn("no custom APT repository", s)
        self.assertIn("debian-archive-keyring", s)
        self.assertIn("private key", s.lower())

    def test_installer_matrix_configs(self):
        part = (INC / "etc/calamares/modules/partition.conf").read_text()
        self.assertIn("luksGeneration: luks2", part)
        self.assertIn("enableLuksAutomatedPartitioning: true", part)
        self.assertIn('defaultFileSystemType: "ext4"', part)
        self.assertIn('"btrfs"', part)
        mount = (INC / "etc/calamares/modules/mount.conf").read_text()
        self.assertIn("subvolume: /@", mount)
        matrix = (ROOT / "docs/security/INSTALLER_TEST_MATRIX.md").read_text()
        for flow in ("LUKS2", "Btrfs", "ext4", "Dual-boot", "Failed"):
            self.assertIn(flow, matrix)

    def test_units_sandboxed(self):
        for name in ("afo-firewall.service", "afo-shield-freshclam.service",
                     "afo-shield-onaccess.service"):
            s = (INC / "etc/systemd/system" / name).read_text()
            self.assertIn("NoNewPrivileges=yes", s, name)
            self.assertIn("PrivateTmp=yes", s, name)
            self.assertIn("CapabilityBoundingSet=", s, name)

    def test_polkit_least_privilege(self):
        # auth_admin everywhere, except Adrian's 2026-12-26 branding
        # auto-apply: allow_active=yes for the fixed helper only.
        tree = ET.parse(INC / "usr/share/polkit-1/actions/org.allforone.policy")
        yes_grants = []
        for action in tree.getroot().iter("action"):
            for e in action.iter():
                if e.tag in ("allow_any", "allow_inactive",
                             "allow_active"):
                    if e.text == "yes":
                        yes_grants.append((action.get("id"), e.tag))
                    else:
                        self.assertTrue(
                            e.text.startswith("auth_admin"),
                            (action.get("id"), e.tag, e.text))
        self.assertEqual(
            yes_grants,
            [("org.allforone.branding-update.autoapply",
              "allow_active")])

    def test_sbom_matches_manifest(self):
        manifest = (INC / "usr/share/afo/release/packages.txt").read_text()
        count = len([l for l in manifest.splitlines() if l.strip()])
        sbom = json.loads(
            (INC / "usr/share/afo/release/sbom.cdx.json").read_text())
        self.assertEqual(sbom["bomFormat"], "CycloneDX")
        self.assertEqual(len(sbom["components"]), count)
        names = {c["name"] for c in sbom["components"]}
        for pkg in ("steam-installer", "clamav", "snapd", "plasma-desktop",
                    "firewalld", "shim-signed", "grub-efi-amd64-signed"):
            self.assertIn(pkg, names)

    def test_no_private_keys_or_tokens_in_tree(self):
        bad = re.compile(
            r"-----BEGIN (RSA |EC |OPENSSH |PGP )?PRIVATE KEY-----|"
            r"ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}")
        hits = []
        for base in ("desktop", "system", "docs", "installer", "scripts",
                     "build/common", "artwork"):
            for p in (ROOT / base).rglob("*"):
                if p.is_file() and p.suffix in (
                        ".md", ".py", ".sh", ".conf", ".json", ".qml",
                        ".cpp", ".h", ".txt", ".service", ".timer", ".policy"):
                    if bad.search(p.read_text(errors="ignore")):
                        hits.append(str(p.relative_to(ROOT)))
        self.assertEqual(hits, [])


if __name__ == "__main__":
    unittest.main()
