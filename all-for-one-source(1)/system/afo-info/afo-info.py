#!/usr/bin/env python3
"""All For One diagnostics interface (Milestone 4).

Read-only, Python standard library only, no root required. Reports system
identity (the original fields, unchanged for backward compatibility) plus
desktop session, both update lanes, firewall/Shield posture, disk/memory
and failed systemd units.

Honest-unknown rule: when a source is absent or unreadable (no systemctl,
not booted under systemd, no APT sources, no meminfo) the value is the
string "unknown" (or None for a list that cannot be determined) -- never
a guessed zero or "inactive". This tool modifies nothing and runs only
read-only queries (``systemctl is-active`` / ``systemctl --failed``).

Debian maintains the kernel, base system, KDE Plasma, drivers, firmware,
applications and security updates; AFO maintains only AFO-original
components/configuration. The two update lanes reported here stay
separate: Debian APT (codename-pinned, e.g. trixie*) and the AFO
branding/assets channel (afo-branding-update).
"""

import argparse
import json
import os
import platform
import re
import shutil
import subprocess
from pathlib import Path

UNKNOWN = "unknown"
DEFAULT_BRANDING_CONF = "/etc/afo/branding-update.conf"
DEFAULT_SOURCES_LIST = "/etc/apt/sources.list"
DEFAULT_SOURCES_DIR = "/etc/apt/sources.list.d"
DEFAULT_MEMINFO = "/proc/meminfo"
# Units whose state describes the security posture. firewalld/afo-firewall
# are the firewall; clamav-daemon + afo-shield-onaccess are AFO Shield.
POSTURE_UNITS = {
    "firewalld": "firewalld.service",
    "afo_firewall": "afo-firewall.service",
    "clamav_daemon": "clamav-daemon.service",
    "afo_shield_onaccess": "afo-shield-onaccess.service",
}


# ------------------------------------------------------------------ utils

def _default_runner(argv):
    """Run a read-only command. Returns (rc, stdout, stderr) or None when
    the binary is missing / times out (caller reports unknown)."""
    if shutil.which(argv[0]) is None:
        return None
    try:
        result = subprocess.run(argv, stdout=subprocess.PIPE,
                                stderr=subprocess.PIPE, text=True,
                                timeout=15, check=False)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return result.returncode, result.stdout, result.stderr


def _read_text(path):
    try:
        return Path(path).read_text(encoding="utf-8", errors="replace")
    except OSError:
        return None


# --------------------------------------------------------------- identity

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
        text = _read_text(name)
        if text is not None:
            return parse_os_release(text)
    return {}


def parse_branding_conf(text):
    cfg = {}
    for line in (text or "").splitlines():
        line = line.strip()
        if line and not line.startswith("#") and "=" in line:
            key, value = line.split("=", 1)
            cfg[key.strip()] = value.strip().strip('"').strip("'")
    return cfg


def branding_lane(path=DEFAULT_BRANDING_CONF):
    """AFO branding/assets lane. ``configured`` is False when the conf file
    is absent; defaults then describe the shipped channel, labelled as
    defaults rather than as read configuration."""
    text = _read_text(path)
    cfg = parse_branding_conf(text) if text is not None else {}
    repo = cfg.get("repo_url",
                   "https://github.com/bbbbbb12331314141414141/aio")
    branch = cfg.get("branch", "main")
    subdir = cfg.get("source_subdir", "all-for-one-source(1)")
    return {
        "configured": text is not None,
        "conf_path": str(path),
        "repo_url": repo,
        "branch": branch,
        "source_subdir": subdir,
        "tool": "afo-branding-update",
        "covers": "AFO branding/assets/themes/AFO app code and config only; "
                  "never Debian packages or APT sources",
        "summary": "%s (branch %s, %s) via afo-branding-update"
                   % (repo, branch, subdir),
    }


def branding_source(path=DEFAULT_BRANDING_CONF):
    """Backward-compatible one-line branding source string."""
    return branding_lane(path)["summary"]


# ------------------------------------------------------------- APT lane

_SUITE_RE = re.compile(r"^[a-z][a-z0-9-]*$")


def parse_apt_sources(text):
    """Parse classic .list and deb822 .sources content.

    Returns a list of {uri, suite, components, types} dicts. Commented and
    malformed lines are skipped; nothing is inferred."""
    entries = []
    if not text:
        return entries
    # deb822 stanzas
    if re.search(r"(?mi)^\s*(Types|URIs|Suites):", text):
        stanza = {}
        def flush():
            if stanza.get("uris") and stanza.get("suites"):
                for suite in stanza["suites"].split():
                    entries.append({
                        "uri": stanza["uris"].split()[0], "suite": suite,
                        "components": stanza.get("components", "").split(),
                        "types": stanza.get("types", "deb").split()})
            stanza.clear()
        for line in text.splitlines():
            line = line.strip()
            if not line:
                flush()
                continue
            if line.startswith("#") or ":" not in line:
                continue
            key, value = line.split(":", 1)
            stanza[key.strip().lower()] = value.strip()
        flush()
        return entries
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        # strip [options]
        line = re.sub(r"\[.*?\]\s*", "", line, count=1)
        parts = line.split()
        if len(parts) < 3 or parts[0] not in ("deb", "deb-src"):
            continue
        entries.append({"uri": parts[1], "suite": parts[2],
                        "components": parts[3:], "types": [parts[0]]})
    return entries


def apt_lane(sources_list=DEFAULT_SOURCES_LIST,
             sources_dir=DEFAULT_SOURCES_DIR):
    """Debian APT lane as configured on disk (read-only; no apt run, no
    network). Suites are reported verbatim; codename pinning is described,
    not enforced here (afo-upgrade-preflight enforces it)."""
    entries, files_read = [], []
    text = _read_text(sources_list)
    if text is not None:
        files_read.append(str(sources_list))
        entries += parse_apt_sources(text)
    directory = Path(sources_dir)
    if directory.is_dir():
        try:
            children = sorted(directory.iterdir())
        except OSError:
            children = []
        for child in children:
            if child.is_file() and child.suffix in (".list", ".sources"):
                text = _read_text(child)
                if text is not None:
                    files_read.append(str(child))
                    entries += parse_apt_sources(text)
    suites = sorted({e["suite"] for e in entries
                     if _SUITE_RE.match(e["suite"])})
    codenames = sorted({s.split("-")[0] for s in suites})
    if not files_read:
        status, detail = UNKNOWN, ("no APT source files readable "
                                   "(%s, %s/)" % (sources_list, sources_dir))
    elif not entries:
        status, detail = UNKNOWN, "APT source files present but no entries parsed"
    else:
        status = "configured"
        detail = ("suites: " + ", ".join(suites) +
                  "; codename-pinned suites are required (never "
                  "stable/testing) -- see afo-upgrade-preflight")
    return {"status": status, "detail": detail, "suites": suites,
            "codenames": codenames, "entries": entries,
            "files_read": files_read,
            "covers": "Debian kernel/base/KDE/drivers/firmware/apps and "
                      "security updates (Debian-maintained; AFO never "
                      "forks, patches or shadows Debian packages)"}


# --------------------------------------------------------------- desktop

def desktop_info(environ=None):
    env = os.environ if environ is None else environ
    def get(key):
        value = (env.get(key) or "").strip()
        return value if value else UNKNOWN
    session_type = get("XDG_SESSION_TYPE")
    wayland = env.get("WAYLAND_DISPLAY")
    display = env.get("DISPLAY")
    if session_type == UNKNOWN:
        if wayland:
            session_type = "wayland"
        elif display:
            session_type = "x11"
    return {
        "desktop": get("XDG_CURRENT_DESKTOP"),
        "session": get("DESKTOP_SESSION"),
        "session_type": session_type,
        "wayland_display": wayland or UNKNOWN,
        "x11_display": display or UNKNOWN,
        "note": "from the calling process environment; unknown outside a "
                "graphical session (e.g. SSH, tty, live-build chroot)",
    }


# ----------------------------------------------------------- disk/memory

def disk_info(paths=("/", "/home")):
    results, seen = [], set()
    for path in paths:
        try:
            device = os.stat(path).st_dev
        except OSError:
            device = None
        if device is not None:
            if device in seen:
                continue
            seen.add(device)
        try:
            usage = shutil.disk_usage(path)
        except (OSError, ValueError) as exc:
            results.append({"path": path, "status": UNKNOWN,
                            "total_bytes": None, "used_bytes": None,
                            "free_bytes": None, "percent_used": None,
                            "detail": "unreadable: %s" % exc})
            continue
        pct = round(usage.used / usage.total * 100.0, 1) if usage.total else None
        results.append({"path": path, "status": "ok" if pct is not None else UNKNOWN,
                        "total_bytes": usage.total, "used_bytes": usage.used,
                        "free_bytes": usage.free, "percent_used": pct,
                        "detail": "%s%% used" % pct if pct is not None else UNKNOWN})
    return results


def parse_meminfo(text):
    values = {}
    for line in (text or "").splitlines():
        match = re.match(r"^(\w+):\s+(\d+)\s*kB", line)
        if match:
            values[match.group(1)] = int(match.group(2)) * 1024
    return values


def memory_info(path=DEFAULT_MEMINFO):
    text = _read_text(path)
    values = parse_meminfo(text) if text is not None else {}
    total = values.get("MemTotal")
    available = values.get("MemAvailable")
    if total is None:
        return {"status": UNKNOWN, "total_bytes": None,
                "available_bytes": None, "used_bytes": None,
                "detail": "%s unreadable or lacks MemTotal" % path}
    used = total - available if available is not None else None
    return {"status": "ok", "total_bytes": total,
            "available_bytes": available, "used_bytes": used,
            "swap_total_bytes": values.get("SwapTotal"),
            "swap_free_bytes": values.get("SwapFree"),
            "detail": "from %s" % path}


# ------------------------------------------------- systemd / posture

def _systemctl(runner, args):
    result = runner(["systemctl"] + args)
    if result is None:
        return None
    rc, out, err = result
    combined = (out + err).lower()
    if "not been booted with systemd" in combined or \
            "failed to connect to bus" in combined:
        return None
    return rc, out.strip(), err.strip()


def unit_state(runner, unit):
    """active/inactive/failed/... verbatim, or unknown. A missing unit
    reports 'inactive' via is-active on some versions, so existence is
    not claimed -- only the state systemctl printed."""
    result = _systemctl(runner, ["is-active", unit])
    if result is None:
        return UNKNOWN
    state = result[1].splitlines()[0].strip() if result[1] else UNKNOWN
    return state or UNKNOWN


def security_posture(runner):
    units = {name: unit_state(runner, unit)
             for name, unit in POSTURE_UNITS.items()}
    known = [s for s in units.values() if s != UNKNOWN]
    if not known:
        status = UNKNOWN
        detail = ("systemctl unavailable or system not booted under "
                  "systemd; firewall/Shield posture unknown (not assumed "
                  "off or on)")
    else:
        status = "reported"
        detail = ("unit states as reported by systemctl is-active; "
                  "'inactive' can also mean the unit is not installed")
    return {"status": status, "detail": detail, "units": units,
            "unit_names": dict(POSTURE_UNITS)}


def parse_failed_units(text):
    units = []
    for line in (text or "").splitlines():
        line = line.strip().lstrip("●* ").strip()
        if not line:
            continue
        name = line.split()[0]
        if "." in name:  # unit names carry a suffix (.service, .mount...)
            units.append(name)
    return units


def failed_units(runner):
    result = _systemctl(runner, ["--failed", "--no-legend", "--plain"])
    if result is None:
        return {"status": UNKNOWN, "units": None,
                "detail": "systemctl unavailable or system not booted "
                          "under systemd; failed units unknown"}
    rc, out, err = result
    if rc != 0 and not out:
        return {"status": UNKNOWN, "units": None,
                "detail": "systemctl --failed failed (rc=%d): %s"
                          % (rc, err or "no output")}
    units = parse_failed_units(out)
    return {"status": "ok" if not units else "failed-units-present",
            "units": units,
            "detail": "%d failed unit(s)" % len(units)}


# ---------------------------------------------------------------- collect

def collect(os_release_paths=("/etc/afo-release", "/etc/os-release"),
            branding_conf=DEFAULT_BRANDING_CONF,
            sources_list=DEFAULT_SOURCES_LIST,
            sources_dir=DEFAULT_SOURCES_DIR,
            meminfo_path=DEFAULT_MEMINFO,
            disk_paths=("/", "/home"),
            environ=None, runner=None):
    runner = runner or _default_runner
    release = read_os_release(os_release_paths)
    branding = branding_lane(branding_conf)
    info = {
        # --- original fields, unchanged (backward compatible) ---
        "name": release.get("NAME", "All For One"),
        "version": release.get("VERSION", "development"),
        "version_id": release.get("VERSION_ID", ""),
        "id": release.get("ID", "afo"),
        "id_like": release.get("ID_LIKE", "debian"),
        "architecture": platform.machine(),
        "kernel": platform.release(),
        "package_maintenance": "Debian maintains system, desktop, and application packages",
        "branding_source": branding["summary"],
        # --- Milestone 4 diagnostics ---
        "system": {
            "hostname": platform.node() or UNKNOWN,
            "os_release": release or UNKNOWN,
            "python": platform.python_version(),
        },
        "desktop": desktop_info(environ),
        "update_lanes": {
            "debian_apt": apt_lane(sources_list, sources_dir),
            "afo_branding": branding,
        },
        "security_posture": security_posture(runner),
        "disk": disk_info(disk_paths),
        "memory": memory_info(meminfo_path),
        "failed_units": failed_units(runner),
    }
    return info


def _human(info):
    lines = [
        "%s %s" % (info["name"], info["version"]),
        "Architecture: %s" % info["architecture"],
        "Kernel: %s" % info["kernel"],
        "Packages: %s" % info["package_maintenance"],
        "Branding/assets: %s" % info["branding_source"],
        "",
        "Desktop: %s (session %s, type %s)" % (
            info["desktop"]["desktop"], info["desktop"]["session"],
            info["desktop"]["session_type"]),
        "Debian APT lane: %s -- %s" % (
            info["update_lanes"]["debian_apt"]["status"],
            info["update_lanes"]["debian_apt"]["detail"]),
        "AFO branding lane: %s (conf %s)" % (
            info["update_lanes"]["afo_branding"]["summary"],
            "present" if info["update_lanes"]["afo_branding"]["configured"]
            else "absent, shipped defaults shown"),
        "Security posture: %s" % info["security_posture"]["detail"],
    ]
    for name, state in info["security_posture"]["units"].items():
        lines.append("  %s (%s): %s" % (
            name, info["security_posture"]["unit_names"][name], state))
    for disk in info["disk"]:
        if disk["total_bytes"] is None:
            lines.append("Disk %s: unknown (%s)" % (disk["path"], disk["detail"]))
        else:
            lines.append("Disk %s: %.1f GiB total, %.1f GiB free (%s)" % (
                disk["path"], disk["total_bytes"] / 1024 ** 3,
                disk["free_bytes"] / 1024 ** 3, disk["detail"]))
    mem = info["memory"]
    if mem["total_bytes"] is None:
        lines.append("Memory: unknown (%s)" % mem["detail"])
    else:
        lines.append("Memory: %.1f GiB total, %s available" % (
            mem["total_bytes"] / 1024 ** 3,
            "%.1f GiB" % (mem["available_bytes"] / 1024 ** 3)
            if mem["available_bytes"] is not None else "unknown"))
    failed = info["failed_units"]
    if failed["units"] is None:
        lines.append("Failed units: unknown (%s)" % failed["detail"])
    elif failed["units"]:
        lines.append("Failed units: %s" % ", ".join(failed["units"]))
    else:
        lines.append("Failed units: none")
    return "\n".join(lines)


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="Show All For One system information and diagnostics "
                    "(read-only)")
    parser.add_argument("--json", action="store_true", help="print JSON")
    args = parser.parse_args(argv)
    info = collect()
    print(json.dumps(info, indent=2, sort_keys=True) if args.json
          else _human(info))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
