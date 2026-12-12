# afo-hardware

AFO-original hardware tooling. See
`docs/hardware/HARDWARE_STRATEGY.md` for the policy this tool supports.

## afo-hardware-report

A read-only hardware report tool (Python 3, standard library only).

It gathers:

- CPU model and core count (from `/proc/cpuinfo`), architecture, kernel
  version
- GPU devices (VGA / 3D / display controllers from `lspci`)
- Network controllers (from `lspci`) and network interfaces (from
  `/sys/class/net`, with driver and operstate where readable)
- Firmware status from `fwupdmgr get-devices --json` when `fwupdmgr`
  is installed; otherwise it honestly reports firmware status as
  unavailable instead of guessing
- Missing-firmware hints from the kernel log (`dmesg`, falling back to
  `/var/log/kern.log`): lines such as "Direct firmware load for
  ... failed"

It never installs anything and never modifies the system. It only reads
`/proc`, `/sys`, and log files, and runs read-only commands (`lspci`,
`dmesg`, `fwupdmgr get-devices`). Anything it cannot read or run is
reported as unavailable. It does not require root, but the kernel log
may be restricted on some systems (`kernel.dmesg_restrict`) and
`/var/log/kern.log` may not be readable; in that case the firmware-hint
section says the log is unavailable.

Usage:

```
./afo-hardware-report            # human-readable text report
./afo-hardware-report --json     # the same report as JSON
```

The report is also the attachment for a device-class enablement record
or an ARM64 hardware profile (see `docs/hardware/HARDWARE_STRATEGY.md`,
sections 3 and 4).

Tests: `tests/test_hardware_report.py` (run from the repository root:
`python3 -m unittest tests.test_hardware_report -v`). The tests feed
faked `lspci` / `dmesg` / `fwupdmgr` output and do not require real
hardware.
