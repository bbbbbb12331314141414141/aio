"""Fixture-based tests for system/afo-update/afo-update (Milestone 4).

No real apt run and no APT mutation: simulations are fixture text and
the CLI is driven with --simulation-file + a temp history file.
"""
import importlib.util
import io
import json
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from importlib.machinery import SourceFileLoader
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "system/afo-update/afo-update"

SIMULATION = """\
Reading package lists... Done
Building dependency tree... Done
The following packages will be upgraded:
  curl libcurl4t64 vim
3 upgraded, 1 newly installed, 1 to remove and 2 not upgraded.
Inst curl [7.88.1-10+deb13u1] (8.14.1-2+deb13u2 trixie-security [amd64])
Inst libcurl4t64 [7.88.1-10+deb13u1] (8.14.1-2+deb13u2 trixie-security [amd64])
Inst vim [2:9.1.1234-2] (2:9.1.1400-1 trixie [amd64])
Inst newpkg (1.0-1 trixie-updates [amd64])
Remv oldpkg [0.9-1]
Conf curl (8.14.1-2+deb13u2 trixie-security [amd64])
"""

NO_ORIGIN = "Inst mystery [1.0] (1.1)\n1 upgraded, 0 newly installed, " \
            "0 to remove and 0 not upgraded.\n"


def load():
    loader = SourceFileLoader("afo_update", str(SCRIPT))
    spec = importlib.util.spec_from_loader("afo_update", loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


upd = load()


class ParseTests(unittest.TestCase):
    def test_parse_and_classify_security_lane(self):
        report = upd.check(SIMULATION)
        self.assertEqual(report["status"], "ok")
        self.assertEqual(report["counts"]["total"], 4)
        self.assertEqual(report["counts"]["security"], 2)
        self.assertEqual(report["counts"]["security_packages"],
                         ["curl", "libcurl4t64"])
        self.assertEqual(report["counts"]["removals"], 1)
        self.assertEqual(report["summary"]["not_upgraded"], 2)
        new = [u for u in report["updates"] if u["package"] == "newpkg"][0]
        self.assertIsNone(new["installed_version"])
        self.assertFalse(new["security"])

    def test_security_only_filter(self):
        report = upd.check(SIMULATION, security_only=True)
        self.assertEqual([u["package"] for u in report["updates"]],
                         ["curl", "libcurl4t64"])
        self.assertEqual(report["counts"]["total"], 4)

    def test_unknown_origin_is_not_guessed(self):
        report = upd.check(NO_ORIGIN)
        self.assertEqual(report["counts"]["security"], 0)
        self.assertEqual(report["counts"]["unknown_origin"], 1)
        self.assertIsNone(report["updates"][0]["security"])

    def test_unavailable_simulation_is_unknown_not_zero(self):
        report = upd.check(runner=lambda argv: None)
        self.assertEqual(report["status"], "unknown")
        self.assertIsNone(report["counts"])
        report = upd.check(runner=lambda argv: (100, "", "apt failed"))
        self.assertEqual(report["status"], "unknown")

    def test_empty_simulation_is_zero_pending(self):
        report = upd.check("0 upgraded, 0 newly installed, 0 to remove "
                           "and 0 not upgraded.\n")
        self.assertEqual(report["counts"]["total"], 0)


class HistoryAndHookTests(unittest.TestCase):
    def test_history_append_and_read(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "sub/history.jsonl"
            upd.append_history(path, {"event": "check", "detail": "x"})
            upd.append_history(path, {"event": "apply-dry-run"})
            entries = upd.read_history(path)
            self.assertEqual([e["event"] for e in entries],
                             ["check", "apply-dry-run"])
            self.assertIn("time", entries[0])
            self.assertEqual(upd.read_history(Path(tmp) / "absent"), [])

    def test_snapshot_hook_states(self):
        self.assertFalse(upd.run_snapshot_hook("")["ok"])
        self.assertFalse(upd.run_snapshot_hook("/nonexistent/hook")["ok"])
        with tempfile.TemporaryDirectory() as tmp:
            hook = Path(tmp) / "hook"
            hook.write_text("#!/bin/sh\nexit 0\n")
            ok = upd.run_snapshot_hook(hook, runner=lambda argv: (0, "done", ""))
            self.assertTrue(ok["ok"])
            bad = upd.run_snapshot_hook(hook, runner=lambda argv: (1, "", "no"))
            self.assertFalse(bad["ok"])


class CliTests(unittest.TestCase):
    def run_cli(self, args):
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            rc = upd.main(args)
        return rc, out.getvalue(), err.getvalue()

    def test_check_list_history_apply_dry_run_and_refusal(self):
        with tempfile.TemporaryDirectory() as tmp:
            sim = Path(tmp) / "sim.txt"
            sim.write_text(SIMULATION)
            history = str(Path(tmp) / "history.jsonl")
            base = ["--simulation-file", str(sim),
                    "--history-file", history]
            rc, out, _ = self.run_cli(["check", "--json"] + base)
            self.assertEqual(rc, 0)
            self.assertEqual(json.loads(out)["counts"]["security"], 2)
            rc, out, _ = self.run_cli(
                ["list", "--security-only", "--no-history"] + base)
            self.assertEqual(rc, 0)
            self.assertIn("curl", out)
            self.assertNotIn("vim 2:", out)
            # Dry-run apply: plan only, nothing performed.
            rc, out, _ = self.run_cli(["apply", "--json"] + base)
            self.assertEqual(rc, 0)
            plan = json.loads(out)
            self.assertTrue(plan["dry_run"])
            self.assertFalse(plan["performed"])
            self.assertIn("no transactional rollback",
                          plan["rollback_limits"])
            self.assertIn("auto-reboot", plan["never"])
            # --apply is refused by the prototype, honestly.
            rc, out, _ = self.run_cli(["apply", "--apply", "--json"] + base)
            self.assertEqual(rc, 3)
            self.assertTrue(json.loads(out)["refused"])
            rc, out, _ = self.run_cli(["history", "--json",
                                       "--history-file", history])
            events = [e["event"] for e in json.loads(out)["entries"]]
            self.assertEqual(events, ["check", "apply-dry-run",
                                      "apply-refused-prototype"])


if __name__ == "__main__":
    unittest.main()
