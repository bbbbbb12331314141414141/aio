"""Tests for afo-upgrade-snapshot + afo-backup-marker (Milestone 4).

Temp dirs + mocked runner/mounts only; no real btrfs, dpkg or /var writes.
"""
import importlib.util
import json
import tempfile
import unittest
from datetime import datetime, timezone
from importlib.machinery import SourceFileLoader
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WHEN = datetime(2026, 12, 12, 12, 0, tzinfo=timezone.utc)

BTRFS_MOUNTS = "/dev/sda2 / btrfs rw,relatime 0 0\n" \
               "proc /proc proc rw 0 0\n"
EXT4_MOUNTS = "/dev/sda2 / ext4 rw,relatime 0 0\n" \
              "/dev/sda3 /home btrfs rw,relatime 0 0\n"


def load(name, rel):
    loader = SourceFileLoader(name, str(ROOT / rel))
    spec = importlib.util.spec_from_loader(name, loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


snap = load("afo_upgrade_snapshot", "system/afo-recovery/afo-upgrade-snapshot")
marker_mod = load("afo_backup_marker", "system/afo-recovery/afo-backup-marker")


class SnapshotTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        (self.dir / "sources.list").write_text(
            "deb http://deb.debian.org/debian trixie main\n")
        (self.dir / "sources.list.d").mkdir()
        (self.dir / "owned-files.txt").write_text("/etc/afo-release\n")
        self.kwargs = dict(
            root="/", snapshot_dir=str(self.dir / "snapshot"),
            btrfs_dest=str(self.dir / "btrfs-root"),
            backup_point=str(self.dir / "backup-point.txt"),
            marker_json=str(self.dir / "backup-marker.json"),
            health_marker=str(self.dir / "backup-marker"),
            apt_sources_list=str(self.dir / "sources.list"),
            apt_sources_dir=str(self.dir / "sources.list.d"),
            owned_files=str(self.dir / "owned-files.txt"),
            label="pre-upgrade", when=WHEN)

    def tearDown(self):
        self.tmp.cleanup()

    def runner_ok(self, argv):
        if argv[:2] == ["btrfs", "subvolume"]:
            return (0, "Create a readonly snapshot", "")
        if argv[:2] == ["dpkg", "--get-selections"]:
            return (0, "bash\t\t\tinstall\n", "")
        return (1, "", "unexpected %r" % (argv,))

    def test_fstype_longest_mount_wins(self):
        self.assertEqual(snap.fstype_for("/", EXT4_MOUNTS), "ext4")
        self.assertEqual(snap.fstype_for("/home/user", EXT4_MOUNTS), "btrfs")
        self.assertEqual(snap.fstype_for("/", ""), "unknown")

    def test_refuses_honestly_when_not_btrfs_and_writes_nothing(self):
        result = snap.create(mounts_text=EXT4_MOUNTS, do_create=True,
                             runner=self.runner_ok, **self.kwargs)
        self.assertEqual(result["status"], "refused")
        self.assertFalse(result["performed"])
        self.assertIn("not a backup", result["detail"])
        self.assertFalse((self.dir / "backup-marker.json").exists())
        self.assertFalse((self.dir / "snapshot").exists())

    def test_dry_run_default_writes_nothing_on_btrfs(self):
        result = snap.create(mounts_text=BTRFS_MOUNTS,
                             runner=self.runner_ok, **self.kwargs)
        self.assertEqual(result["status"], "dry-run")
        self.assertFalse((self.dir / "backup-marker.json").exists())

    def test_create_on_btrfs_writes_snapshot_and_markers(self):
        result = snap.create(mounts_text=BTRFS_MOUNTS, do_create=True,
                             runner=self.runner_ok, **self.kwargs)
        self.assertEqual(result["status"], "created")
        snap_dir = self.dir / "snapshot"
        self.assertIn("bash", (snap_dir / "dpkg-selections.txt").read_text())
        self.assertTrue((snap_dir / "apt-sources/sources.list").is_file())
        self.assertEqual((snap_dir / "afo-owned-files.txt").read_text(),
                         "/etc/afo-release\n")
        marker = json.loads((self.dir / "backup-marker.json").read_text())
        self.assertEqual(marker["method"], "btrfs-readonly-snapshot")
        self.assertEqual(marker["time"], WHEN.isoformat())
        health_first = (self.dir / "backup-marker").read_text().splitlines()[0]
        self.assertEqual(health_first, WHEN.isoformat())
        self.assertIn("btrfs-readonly-snapshot",
                      (self.dir / "backup-point.txt").read_text())

    def test_btrfs_failure_writes_no_marker(self):
        result = snap.create(
            mounts_text=BTRFS_MOUNTS, do_create=True,
            runner=lambda argv: (1, "", "ERROR: not a subvolume"),
            **self.kwargs)
        self.assertEqual(result["status"], "failed")
        self.assertFalse((self.dir / "backup-marker.json").exists())

    def test_bad_label_refused(self):
        kwargs = dict(self.kwargs, label="../escape")
        result = snap.create(mounts_text=BTRFS_MOUNTS, do_create=True,
                             runner=self.runner_ok, **kwargs)
        self.assertEqual(result["status"], "refused")


class BackupMarkerTests(unittest.TestCase):
    def test_requires_method_and_location(self):
        with self.assertRaises(ValueError):
            marker_mod.build_marker("", "/media/usb")
        with self.assertRaises(ValueError):
            marker_mod.build_marker("disk-image", "  ")

    def test_write_and_read_marker_forms(self):
        with tempfile.TemporaryDirectory() as tmp:
            marker = marker_mod.build_marker(
                "disk-image", "/media/usb/afo.img", "weekly", when=WHEN)
            self.assertIn("not verified", marker["verification"])
            written = marker_mod.write_marker(
                marker, str(Path(tmp) / "m.json"), str(Path(tmp) / "m"),
                str(Path(tmp) / "backup-point.txt"))
            self.assertEqual(len(written), 3)
            read = marker_mod.read_marker(str(Path(tmp) / "m.json"))
            self.assertEqual(read["method"], "disk-image")
            self.assertEqual(
                (Path(tmp) / "m").read_text().splitlines()[0],
                WHEN.isoformat())
            self.assertIsNone(marker_mod.read_marker(
                str(Path(tmp) / "absent.json")))

    def test_cli_dry_run_default(self):
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "m.json"
            rc = marker_mod.main([
                "write", "--method", "disk-image", "--location", "/x",
                "--marker-json", str(target),
                "--health-marker", str(Path(tmp) / "m")])
            self.assertEqual(rc, 0)
            self.assertFalse(target.exists())


if __name__ == "__main__":
    unittest.main()
