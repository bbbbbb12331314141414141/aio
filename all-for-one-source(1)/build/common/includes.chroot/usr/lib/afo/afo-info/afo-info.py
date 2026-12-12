#!/usr/bin/env python3
"""Print All For One system identity and platform information.

This is the first AFO-original system utility. It intentionally uses only
the Python standard library and does not require root.
"""

import argparse
import json
import platform
from pathlib import Path


def parse_os_release(text):
    values = {}
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        values[key.strip()] = value.strip().strip('"').strip("'")
    return values


def read_os_release(paths=("/etc/afo-release", "/etc/os-release")):
    for name in paths:
        path = Path(name)
        if path.is_file():
            return parse_os_release(path.read_text(encoding="utf-8", errors="replace"))
    return {}


def collect():
    release = read_os_release()
    return {
        "name": release.get("NAME", "All For One"),
        "version": release.get("VERSION", "development"),
        "version_id": release.get("VERSION_ID", ""),
        "id": release.get("ID", "afo"),
        "id_like": release.get("ID_LIKE", "debian"),
        "architecture": platform.machine(),
        "kernel": platform.release(),
        "package_maintenance": "Debian maintains system, desktop, and application packages",
    }


def main():
    parser = argparse.ArgumentParser(description="Show All For One system information")
    parser.add_argument("--json", action="store_true", help="print JSON")
    args = parser.parse_args()
    info = collect()
    if args.json:
        print(json.dumps(info, indent=2, sort_keys=True))
    else:
        print(f"{info['name']} {info['version']}")
        print(f"Architecture: {info['architecture']}")
        print(f"Kernel: {info['kernel']}")
        print(f"Packages: {info['package_maintenance']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
