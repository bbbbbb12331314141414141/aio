"""Milestone 5 packaging: AFO-original .debs + local APT repo snapshot.

Builds the three packages into a temp dir and verifies metadata, file
layout, disjointness from Debian-owned paths (by construction: no
Conflicts/Replaces/Breaks, no /usr/local, no shadowed conffiles),
temp-root install, unsigned repo metadata, and the signing tooling
with an ephemeral throwaway key that never enters the tree.
"""
import hashlib
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PACKAGES = ["afo-branding", "afo-desktop-config", "afo-system-config"]
VERSION = "0.1.0~alpha.1-1"


def run(*args, **kwargs):
    return subprocess.run(args, text=True, capture_output=True, check=False, **kwargs)


def deb_fields(deb):
    out = run("dpkg-deb", "-f", str(deb)).stdout
    fields, key = {}, None
    for line in out.splitlines():
        if line[:1] in " \t":
            fields[key] += "\n" + line
        else:
            key, _, value = line.partition(":")
            fields[key.strip()] = value.strip()
    return fields


def deb_files(deb):
    out = run("dpkg-deb", "-c", str(deb)).stdout
    return ["/" + line.split()[-1].removeprefix("./")
            for line in out.splitlines() if line.startswith("-")]


class PackagingTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp(prefix="afo-packaging-test-"))
        cls.dist = cls.tmp / "dist"
        result = run(sys.executable, str(ROOT / "packaging/build-packages.py"),
                     "--out", str(cls.dist))
        assert result.returncode == 0, result.stdout + result.stderr
        cls.debs = {p: cls.dist / f"{p}_{VERSION}_all.deb" for p in PACKAGES}

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def test_packages_built_arch_all_no_shadowing_relationships(self):
        for pkg, deb in self.debs.items():
            self.assertTrue(deb.is_file(), deb)
            fields = deb_fields(deb)
            self.assertEqual(fields["Package"], pkg)
            self.assertEqual(fields["Version"], VERSION)
            self.assertEqual(fields["Architecture"], "all")
            for forbidden in ("Conflicts", "Replaces", "Breaks"):
                self.assertNotIn(forbidden, fields, f"{pkg} must not shadow Debian")

    def test_contents_disjoint_and_no_debian_paths(self):
        seen = {}
        for pkg, deb in self.debs.items():
            for path in deb_files(deb):
                self.assertNotIn(path, seen, f"{path} in {seen.get(path)} and {pkg}")
                seen[path] = pkg
                self.assertFalse(path.startswith("/usr/local/"), path)
                self.assertNotIn(path, ("/etc/os-release",
                                        "/etc/plymouth/plymouthd.conf",
                                        "/etc/xdg/kscreenlockerrc",
                                        "/etc/skel/.config/kscreenlockerrc"))
        # Spot-check the intended payload of each package.
        self.assertIn("/usr/share/sddm/themes/afo/Main.qml",
                      deb_files(self.debs["afo-branding"]))
        self.assertIn("/etc/sddm.conf.d/10-afo-theme.conf",
                      deb_files(self.debs["afo-desktop-config"]))
        self.assertIn("/usr/lib/systemd/system/afo-firewall.service",
                      deb_files(self.debs["afo-system-config"]))
        # Live-session autologin must never ship in an installed package.
        payload = (ROOT / "packaging/afo-desktop-config/payload/etc/"
                   "sddm.conf.d/10-afo-theme.conf").read_text()
        self.assertNotIn("Autologin", payload)

    def test_etc_files_are_conffiles(self):
        for pkg, deb in self.debs.items():
            control = self.tmp / f"control-{pkg}"
            self.assertEqual(run("dpkg-deb", "-e", str(deb), str(control)).returncode, 0)
            conffiles = set((control / "conffiles").read_text().split())
            etc_files = {p for p in deb_files(deb) if p.startswith("/etc/")}
            self.assertEqual(conffiles, etc_files, pkg)

    def test_manifests_sources_exist(self):
        for pkg in PACKAGES:
            for line in (ROOT / f"packaging/{pkg}/install.tsv").read_text().splitlines():
                if line.strip() and not line.startswith("#"):
                    src = line.split("\t")[0]
                    self.assertTrue((ROOT / src).is_file(), f"{pkg}: {src}")

    def test_no_secrets_in_packaging_tree(self):
        patterns = [r"BEGIN (PGP|OPENSSH|RSA|EC) PRIVATE KEY",
                    r"BEGIN PGP PRIVATE KEY BLOCK"]
        for path in (ROOT / "packaging").rglob("*"):
            if path.is_file() and path.suffix not in (".deb", ".gz", ".png") \
                    and "dist" not in path.parts and "repo" not in path.parts:
                text = path.read_text(errors="ignore")
                for pattern in patterns:
                    self.assertIsNone(re.search(pattern, text), str(path))
        self.assertFalse(list((ROOT / "packaging/keys").glob("*.gpg")),
                         "no production public key exists yet")

    def test_temp_root_install(self):
        root = self.tmp / "root"
        (root / "var/lib/dpkg").mkdir(parents=True)
        result = run("dpkg", f"--root={root}", f"--admindir={root}/var/lib/dpkg",
                     "--force-depends", "-i",
                     *[str(self.debs[p]) for p in PACKAGES])
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        for rel in ("etc/afo-release", "etc/xdg/kdeglobals",
                    "usr/share/wallpapers/AFOHeroDark/metadata.json",
                    "usr/lib/systemd/system/afo-shield-onaccess.service",
                    "usr/bin/afo-health"):
            self.assertTrue((root / rel).is_file(), rel)

    def apt_update(self, repo, source_options, arch="amd64"):
        base = self.tmp / f"apt-{arch}-{abs(hash((str(repo), source_options))) % 99999}"
        for sub in ("state/lists/partial", "cache/archives/partial",
                    "etc/preferences.d"):
            (base / sub).mkdir(parents=True, exist_ok=True)
        (base / "etc/sources.list").write_text(
            f"deb [{source_options} arch={arch}] file://{repo} trixie main\n")
        opts = [f"-oDir::State={base}/state", f"-oDir::Cache={base}/cache",
                f"-oDir::Etc={base}/etc",
                f"-oDir::Etc::sourcelist={base}/etc/sources.list",
                "-oDir::Etc::sourceparts=-", f"-oAPT::Architecture={arch}"]
        update = run("apt-get", *opts, "update")
        policy = run("apt-cache", *opts, "policy", *PACKAGES)
        return update, policy

    @unittest.skipUnless(shutil.which("apt-get"), "apt-get unavailable")
    def test_unsigned_repo_snapshot_metadata_and_apt(self):
        repo = self.tmp / "repo"
        result = run(sys.executable,
                     str(ROOT / "packaging/make-repo-snapshot.py"),
                     "--debs", str(self.dist), "--out", str(repo))
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("UNSIGNED", result.stdout)
        self.assertFalse((repo / "dists/trixie/InRelease").exists())
        # Release hashes must match the index files they describe.
        release = (repo / "dists/trixie/Release").read_text()
        for digest, size, rel in re.findall(
                r"^ ([0-9a-f]{64}) +(\d+) (main/\S+)$", release, re.M):
            data = (repo / "dists/trixie" / rel).read_bytes()
            self.assertEqual(hashlib.sha256(data).hexdigest(), digest)
            self.assertEqual(len(data), int(size))
        # trusted=yes is test-only: an unsigned snapshot must never be a
        # shipped update source (see packaging/README.md).
        update, policy = self.apt_update(repo, "trusted=yes")
        self.assertEqual(update.returncode, 0, update.stdout + update.stderr)
        self.assertEqual(policy.stdout.count(f"Candidate: {VERSION}"), 3)
        # arm64 index lists the same arch:all packages.
        update, policy = self.apt_update(repo, "trusted=yes", arch="arm64")
        self.assertEqual(update.returncode, 0, update.stdout + update.stderr)
        self.assertEqual(policy.stdout.count(f"Candidate: {VERSION}"), 3)

    @unittest.skipUnless(shutil.which("gpg") and shutil.which("apt-get"),
                         "gpg/apt-get unavailable")
    def test_signing_tooling_with_ephemeral_key(self):
        # Signing with a gnupg home inside the tree must be refused.
        refused = run(sys.executable,
                      str(ROOT / "packaging/make-repo-snapshot.py"),
                      "--debs", str(self.dist), "--out", str(self.tmp / "x"),
                      "--sign-key", "whatever",
                      "--gnupg-home", str(ROOT / "packaging/keys"))
        self.assertNotEqual(refused.returncode, 0)
        self.assertIn("inside the repository tree", refused.stderr)

        home = self.tmp / "gnupg"
        home.mkdir(mode=0o700)
        env = dict(os.environ, GNUPGHOME=str(home))
        gen = run("gpg", "--batch", "--pinentry-mode", "loopback",
                  "--passphrase", "", "--quick-gen-key",
                  "AFO Packaging Test <test@example.invalid>",
                  "ed25519", "sign", "never", env=env)
        self.assertEqual(gen.returncode, 0, gen.stdout + gen.stderr)
        fpr = run("gpg", "--batch", "--with-colons", "--list-keys",
                  env=env).stdout
        fingerprint = re.search(r"^fpr:+([0-9A-F]+):", fpr, re.M).group(1)
        public = self.tmp / "afo-test-public.gpg"
        export = subprocess.run(
            ["gpg", "--batch", "--export", fingerprint],
            capture_output=True, check=False, env=env)
        public.write_bytes(export.stdout)

        repo = self.tmp / "repo-signed"
        result = run(sys.executable,
                     str(ROOT / "packaging/make-repo-snapshot.py"),
                     "--debs", str(self.dist), "--out", str(repo),
                     "--sign-key", fingerprint, "--gnupg-home", str(home))
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("SIGNED", result.stdout)
        self.assertTrue((repo / "dists/trixie/InRelease").is_file())
        self.assertTrue((repo / "dists/trixie/Release.gpg").is_file())

        update, policy = self.apt_update(repo, f"signed-by={public}")
        self.assertEqual(update.returncode, 0, update.stdout + update.stderr)
        self.assertEqual(policy.stdout.count(f"Candidate: {VERSION}"), 3)

        # Tampering with Release after signing must break apt verification.
        tampered = self.tmp / "repo-tampered"
        shutil.copytree(repo, tampered)
        (tampered / "dists/trixie/InRelease").unlink()
        release = tampered / "dists/trixie/Release"
        release.write_text(release.read_text().replace("Origin: All For One",
                                                       "Origin: Tampered"))
        update, _ = self.apt_update(tampered, f"signed-by={public}")
        self.assertNotEqual(update.returncode, 0)


if __name__ == "__main__":
    unittest.main()
