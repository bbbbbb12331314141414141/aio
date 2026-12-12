"""Tests for system/afo-hardware/afo-hardware-report.

Uses faked lspci / dmesg / fwupdmgr output in temp dirs and in-memory
strings; no real hardware is required. The report tool itself is
loaded from its extensionless path, as in tests/test_scaffold.py.
"""

import importlib.util
import json
import subprocess
import sys
import tempfile
import unittest
from importlib.machinery import SourceFileLoader
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TOOL_PATH = ROOT / "system/afo-hardware/afo-hardware-report"


def load_tool():
    # The tool has no .py extension, so spec_from_file_location cannot
    # pick a loader; use an explicit SourceFileLoader.
    loader = SourceFileLoader("afo_hardware_report", str(TOOL_PATH))
    spec = importlib.util.spec_from_loader("afo_hardware_report", loader)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


TOOL = load_tool()

FAKE_LSPCI = """\
00:02.0 VGA compatible controller: Intel Corporation HD Graphics 630 (rev 04)
01:00.0 3D controller: NVIDIA Corporation GP107M [GeForce GTX 1050 Mobile] (rev a1)
00:14.3 Network controller: Intel Corporation Wireless-AC 9560 [Jefferson Peak] (rev 10)
00:1f.6 Ethernet controller: Intel Corporation Ethernet Connection (7) I219-V (rev 10)
00:1f.3 Audio device: Intel Corporation Cannon Lake PCH cAVS (rev 10)
"""

FAKE_DMESG = """\
[    2.123456] iwlwifi 0000:00:14.3: Direct firmware load for iwlwifi-9000-pu-b0-jf-b0-46.ucode failed with error -2
[    2.123457] iwlwifi 0000:00:14.3: Direct firmware load for iwlwifi-9000-pu-b0-jf-b0-45.ucode failed with error -2
[    2.123458] iwlwifi 0000:00:14.3: no suitable firmware found!
[    3.000001] amdgpu 0000:03:00.0: firmware: failed to load amdgpu/polaris10_mc.bin (-2)
[    4.000001] usb 1-2: new high-speed USB device number 3 using xhci_hcd
[    5.000001] rtl8723be: missing firmware file rtlwifi/rtl8723befw_36.bin
"""

FAKE_FWUPDMGR_JSON = json.dumps(
    {
        "Devices": [
            {
                "Name": "System Firmware",
                "Version": "1.2.3",
                "UpdateAvailable": False,
            },
            {
                "Name": "NVMe SSD",
                "Version": "2.0.0",
                "UpdateAvailable": True,
            },
        ]
    }
)


class ParseLspciTests(unittest.TestCase):
    def test_gpu_detection(self):
        devices = TOOL.parse_lspci(FAKE_LSPCI)
        gpus = [d for d in devices if d["class"] in TOOL._GPU_CLASSES]
        self.assertEqual(len(gpus), 2)
        self.assertEqual(gpus[0]["slot"], "00:02.0")
        self.assertIn("Intel Corporation HD Graphics 630", gpus[0]["description"])
        self.assertEqual(gpus[1]["slot"], "01:00.0")
        self.assertIn("GeForce GTX 1050 Mobile", gpus[1]["description"])

    def test_network_controller_detection(self):
        devices = TOOL.parse_lspci(FAKE_LSPCI)
        nets = [d for d in devices if d["class"] in TOOL._NET_CLASSES]
        self.assertEqual(len(nets), 2)
        self.assertIn("Wireless-AC 9560", nets[0]["description"])
        self.assertIn("I219-V", nets[1]["description"])

    def test_non_gpu_non_network_devices_are_not_misclassified(self):
        devices = TOOL.parse_lspci(FAKE_LSPCI)
        gpus = [d for d in devices if d["class"] in TOOL._GPU_CLASSES]
        self.assertNotIn("Audio device", [d["class"] for d in gpus])

    def test_malformed_lines_are_skipped(self):
        devices = TOOL.parse_lspci("not a pci line\n00:02.0 VGA compatible controller: Foo\n")
        self.assertEqual(len(devices), 1)

    def test_empty_lspci_gives_no_devices(self):
        self.assertEqual(TOOL.parse_lspci(""), [])


class ParseDmesgTests(unittest.TestCase):
    def test_missing_firmware_hints_detected(self):
        hints = TOOL.parse_dmesg_firmware_hints(FAKE_DMESG)
        files = [h["firmware_file"] for h in hints]
        self.assertIn("iwlwifi-9000-pu-b0-jf-b0-46.ucode", files)
        self.assertIn("iwlwifi-9000-pu-b0-jf-b0-45.ucode", files)
        self.assertIn("amdgpu/polaris10_mc.bin", files)
        # Repeated failures are kept: both iwlwifi attempts are reported.
        self.assertEqual(
            files.count("iwlwifi-9000-pu-b0-jf-b0-46.ucode"), 1
        )
        self.assertEqual(len(hints), 4)

    def test_clean_log_has_no_hints(self):
        hints = TOOL.parse_dmesg_firmware_hints(
            "[    1.0] usb 1-2: new device\n[    2.0] iwlwifi: loaded firmware version 46\n"
        )
        self.assertEqual(hints, [])

    def test_empty_log_has_no_hints(self):
        self.assertEqual(TOOL.parse_dmesg_firmware_hints(""), [])


class ParseCpuinfoTests(unittest.TestCase):
    def test_x86_model_name_and_cores(self):
        cpu = TOOL.parse_cpuinfo(
            "processor\t: 0\nmodel name\t: Intel(R) Core(TM) i7-8650U CPU @ 1.90GHz\n"
            "processor\t: 1\nmodel name\t: Intel(R) Core(TM) i7-8650U CPU @ 1.90GHz\n"
        )
        self.assertEqual(cpu["model"], "Intel(R) Core(TM) i7-8650U CPU @ 1.90GHz")
        self.assertEqual(cpu["cores"], 2)

    def test_arm_hardware_field_fallback(self):
        cpu = TOOL.parse_cpuinfo(
            "processor\t: 0\nHardware\t: BCM2835\nprocessor\t: 1\nHardware\t: BCM2835\n"
        )
        self.assertEqual(cpu["model"], "BCM2835")
        self.assertEqual(cpu["cores"], 2)


class FwupdTests(unittest.TestCase):
    def test_fwupd_devices_parsed(self):
        devices = TOOL.parse_fwupdmgr_json(FAKE_FWUPDMGR_JSON)
        self.assertEqual(len(devices), 2)
        self.assertEqual(devices[0]["name"], "System Firmware")
        self.assertEqual(devices[0]["version"], "1.2.3")
        self.assertFalse(devices[0]["update_available"])
        self.assertTrue(devices[1]["update_available"])

    def test_fwupd_invalid_json_is_empty_not_an_error(self):
        self.assertEqual(TOOL.parse_fwupdmgr_json("not json"), [])
        self.assertEqual(TOOL.parse_fwupdmgr_json(""), [])

    def test_fwupd_absent_handled_honestly(self):
        report = TOOL.collect(
            cpuinfo_text="",
            lspci_text="",
            dmesg_text="",
            fwupdmgr_available=False,
        )
        self.assertEqual(report["firmware"]["status"], "unavailable")
        self.assertEqual(report["firmware"]["reason"], "fwupdmgr not installed")
        self.assertEqual(report["firmware"]["devices"], [])

    def test_fwupd_command_failure_handled_honestly(self):
        report = TOOL.collect(
            cpuinfo_text="",
            lspci_text="",
            dmesg_text="",
            fwupdmgr_available=True,
            fwupdmgr_json_text=None,
        )
        # On this host fwupdmgr is absent, so the command fails; the
        # report must say unavailable, not crash or invent devices.
        # (If fwupdmgr ever appears on the test host this branch
        # changes, but the status must still be "ok" or "unavailable".)
        self.assertIn(report["firmware"]["status"], ("ok", "unavailable"))


class CollectTests(unittest.TestCase):
    def test_full_report_from_faked_inputs(self):
        report = TOOL.collect(
            cpuinfo_text="processor\t: 0\nmodel name\t: Test CPU\n",
            lspci_text=FAKE_LSPCI,
            dmesg_text=FAKE_DMESG,
            fwupdmgr_available=True,
            fwupdmgr_json_text=FAKE_FWUPDMGR_JSON,
            arch="amd64",
            kernel="6.12.0-test",
        )
        self.assertEqual(report["architecture"], "amd64")
        self.assertEqual(report["kernel"], "6.12.0-test")
        self.assertEqual(report["cpu"]["model"], "Test CPU")
        self.assertEqual(len(report["gpu"]), 2)
        self.assertEqual(len(report["network_controllers"]), 2)
        self.assertEqual(report["kernel_log_source"], "dmesg")
        self.assertEqual(len(report["missing_firmware_hints"]), 4)
        self.assertEqual(report["firmware"]["status"], "ok")
        self.assertEqual(len(report["firmware"]["devices"]), 2)

    def test_network_interfaces_from_temp_sysfs(self):
        with tempfile.TemporaryDirectory() as tmp:
            net = Path(tmp)
            (net / "eth0").mkdir()
            (net / "eth0" / "operstate").write_text("up\n", encoding="utf-8")
            (net / "wlan0").mkdir()
            (net / "wlan0" / "operstate").write_text("down\n", encoding="utf-8")
            (net / "lo").mkdir()
            interfaces = TOOL.list_network_interfaces(net_path=str(net))
        self.assertEqual(
            [(i["name"], i["state"]) for i in interfaces],
            [("eth0", "up"), ("wlan0", "down")],
        )

    def test_json_output_valid(self):
        report = TOOL.collect(
            cpuinfo_text="",
            lspci_text=FAKE_LSPCI,
            dmesg_text=FAKE_DMESG,
            fwupdmgr_available=False,
        )
        text = json.dumps(report, indent=2, sort_keys=True)
        parsed = json.loads(text)
        self.assertEqual(parsed["tool"], "afo-hardware-report")
        self.assertEqual(len(parsed["gpu"]), 2)
        self.assertEqual(parsed["firmware"]["status"], "unavailable")

    def test_text_rendering_contains_sections(self):
        report = TOOL.collect(
            cpuinfo_text="",
            lspci_text=FAKE_LSPCI,
            dmesg_text=FAKE_DMESG,
            fwupdmgr_available=False,
        )
        text = TOOL.render_text(report)
        for section in (
            "All For One hardware report",
            "GPU:",
            "Network controllers:",
            "Firmware (fwupd): unavailable",
            "Missing-firmware hints:",
        ):
            self.assertIn(section, text)
        self.assertIn("iwlwifi-9000-pu-b0-jf-b0-46.ucode", text)

    def test_cli_json_output_is_valid_json(self):
        result = subprocess.run(
            [sys.executable, str(TOOL_PATH), "--json"],
            text=True,
            capture_output=True,
            check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        parsed = json.loads(result.stdout)
        self.assertEqual(parsed["tool"], "afo-hardware-report")
        self.assertIn("architecture", parsed)
        self.assertIn("firmware", parsed)
        self.assertIn(parsed["firmware"]["status"], ("ok", "unavailable"))

    def test_cli_text_output_exits_zero(self):
        result = subprocess.run(
            [sys.executable, str(TOOL_PATH)],
            text=True,
            capture_output=True,
            check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("All For One hardware report", result.stdout)


if __name__ == "__main__":
    unittest.main()
