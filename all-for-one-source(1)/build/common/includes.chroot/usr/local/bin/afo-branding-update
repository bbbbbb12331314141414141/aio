#!/usr/bin/env python3
"""All For One branding/assets update channel.

Fetches AFO-original branding, assets, themes and AFO apps from the AFO
GitHub repository and applies them ONLY to an explicit allowlist of
AFO-owned paths.

Lane rules (non-negotiable):
- Debian APT (trixie / trixie-updates / trixie-security) is the only
  source for packages, Debian-managed apps, system and environment
  updates. This tool never touches APT sources and never installs or
  removes Debian packages.
- This channel updates only AFO-owned branding, assets, themes,
  wallpapers, login/boot theming, AFO-original apps and AFO config.
- Nothing fetched is ever executed by this tool (no scripts, no hooks).
- The repository is unsigned. Verification is HTTPS transport, the
  path allowlist, and explicit user approval before apply -- not
  cryptographic signing. `check` and `dry-run` are read-only.
"""

import argparse
import hashlib
import json
import os
import platform
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path, PurePosixPath

DEFAULT_CONFIG = "/etc/afo/branding-update.conf"
DEFAULTS = {
    "repo_url": "https://github.com/bbbbbb12331314141414141/aio",
    "branch": "main",
    "source_subdir": "all-for-one-source(1)",
}

# Destination prefixes (relative to /) this channel may write. Everything
# else -- in particular etc/apt/ and every Debian-owned path -- is refused.
ALLOW_PREFIXES = (
    "usr/share/afo/",
    "usr/share/afo-shield/",
    "usr/lib/afo/",
    "usr/share/wallpapers/AFOHeroDark/",
    "usr/share/wallpapers/AFOHeroLight/",
    "usr/share/wallpapers/AFOSubtle/",
    "usr/share/sddm/themes/afo/",
    "usr/share/plymouth/themes/afo/",
    "usr/share/grub/themes/afo/",
    "usr/share/plasma/look-and-feel/org.allforone.desktop/",
    "usr/share/icons/hicolor/scalable/apps/afo-",
    "usr/share/applications/afo-",
    "usr/share/doc/afo/",
    "etc/xdg/autostart/afo-",
    "etc/default/grub.d/afo-",
    "etc/systemd/system/afo-",
    "etc/calamares/branding/afo/",
    "etc/afo/",
    "usr/local/bin/afo-",
    "usr/libexec/afo-",
)
ALLOW_FILES = {
    "etc/afo-release",
    "etc/sddm.conf.d/10-afo.conf",
    "etc/plymouth/plymouthd.conf",
    "usr/bin/afo-security",
    # AFO desktop defaults (branding/config, not Debian package files).
    "etc/xdg/kded5rc", "etc/xdg/kded6rc", "etc/xdg/kdeglobals",
    "etc/xdg/kscreenlockerrc",
    "etc/xdg/plasma-org.kde.plasma.desktop-appletsrc",
    "etc/xdg/plasma-welcomerc",
    "etc/skel/.config/kdeglobals", "etc/skel/.config/kscreenlockerrc",
    "etc/skel/.config/plasma-org.kde.plasma.desktop-appletsrc",
    "etc/firewalld/zones/afo.xml", "etc/nftables/afo.nft",
}
# Never update this tool through itself.
SELF_PATH = "usr/local/bin/afo-branding-update"


def parse_config(text):
    cfg = dict(DEFAULTS)
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        key, value = key.strip(), value.strip().strip('"').strip("'")
        if key in DEFAULTS and value:
            cfg[key] = value
    return cfg


def load_config(path):
    p = Path(path)
    if p.is_file():
        return parse_config(p.read_text(encoding="utf-8", errors="replace"))
    return dict(DEFAULTS)


def validate_config(cfg):
    url = cfg["repo_url"]
    if not url.startswith("https://github.com/"):
        raise ValueError("repo_url must be an https://github.com/ URL: %r" % url)
    if cfg["branch"].startswith("-") or ".." in cfg["branch"]:
        raise ValueError("invalid branch: %r" % cfg["branch"])
    sub = PurePosixPath(cfg["source_subdir"])
    if sub.is_absolute() or ".." in sub.parts:
        raise ValueError("invalid source_subdir: %r" % cfg["source_subdir"])
    return cfg


def is_allowlisted(rel):
    """rel: POSIX path relative to filesystem root."""
    if rel == SELF_PATH:
        return False
    if rel in ALLOW_FILES:
        return True
    return any(rel.startswith(prefix) for prefix in ALLOW_PREFIXES)


def sha256_of(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def is_elf(path):
    try:
        with open(path, "rb") as fh:
            return fh.read(4) == b"\x7fELF"
    except OSError:
        return False


def plan(payload_root, dest_root, machine=None):
    """Compare payload (includes.chroot tree) against dest_root.

    Returns dict with changed/new/unchanged/skipped/rejected entries.
    Pure inspection: writes nothing.
    """
    machine = machine or platform.machine()
    payload_root, dest_root = Path(payload_root), Path(dest_root)
    result = {"changed": [], "new": [], "unchanged": [],
              "skipped": [], "rejected": []}
    if not payload_root.is_dir():
        raise ValueError("payload tree not found: %s" % payload_root)
    for dirpath, dirnames, filenames in os.walk(payload_root):
        # Do not descend into symlinked directories.
        dirnames[:] = [d for d in dirnames
                       if not os.path.islink(os.path.join(dirpath, d))]
        entries = list(filenames)
        for d in os.listdir(dirpath):
            if os.path.islink(os.path.join(dirpath, d)):
                entries.append(d)
        for name in sorted(set(entries)):
            src = Path(dirpath) / name
            rel = src.relative_to(payload_root).as_posix()
            # Path traversal / absolute rejection.
            parts = PurePosixPath(rel).parts
            if PurePosixPath(rel).is_absolute() or ".." in parts:
                result["rejected"].append((rel, "path traversal"))
                continue
            if not is_allowlisted(rel):
                result["rejected"].append((rel, "not in AFO allowlist"))
                continue
            dest = dest_root / rel
            if src.is_symlink():
                target = os.readlink(src)
                # Symlink must resolve inside the destination root.
                resolved = os.path.normpath(
                    os.path.join(str(dest.parent), target))
                root_abs = os.path.abspath(str(dest_root))
                if os.path.isabs(target) or not (
                        resolved == root_abs or
                        resolved.startswith(root_abs + os.sep)):
                    result["rejected"].append((rel, "symlink escapes root"))
                    continue
                if dest.is_symlink() and os.readlink(dest) == target:
                    result["unchanged"].append(rel)
                elif dest.exists() or dest.is_symlink():
                    result["changed"].append(rel)
                else:
                    result["new"].append(rel)
                continue
            if is_elf(src) and machine not in ("x86_64", "AMD64"):
                result["skipped"].append(
                    (rel, "amd64 binary, machine is %s; rebuild from "
                          "source on this architecture" % machine))
                continue
            if not dest.exists():
                result["new"].append(rel)
            elif dest.is_symlink() or sha256_of(src) != sha256_of(dest):
                result["changed"].append(rel)
            else:
                result["unchanged"].append(rel)
    return result


def fetch(cfg, workdir):
    """Shallow-clone the repo over HTTPS. Returns (source_root, commit)."""
    clone = Path(workdir) / "repo"
    url = cfg["repo_url"]
    if not url.endswith(".git"):
        url += ".git"
    subprocess.run(
        ["git", "clone", "--depth", "1", "--branch", cfg["branch"],
         "--", url, str(clone)],
        check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        text=True, timeout=600)
    commit = subprocess.run(
        ["git", "-C", str(clone), "rev-parse", "HEAD"],
        check=True, stdout=subprocess.PIPE, text=True).stdout.strip()
    source = clone / cfg["source_subdir"]
    if not source.is_dir():
        raise ValueError("source subdir %r not found in fetched repo"
                         % cfg["source_subdir"])
    return source, commit


def apply_plan(payload_root, dest_root, the_plan, commit, cfg):
    """Back up, then replace changed/new files; roll back on failure."""
    payload_root, dest_root = Path(payload_root), Path(dest_root)
    stamp = time.strftime("%Y%m%dT%H%M%S")
    state_dir = dest_root / "var/lib/afo/branding-update"
    backup_dir = state_dir / "backups" / stamp
    todo = the_plan["changed"] + the_plan["new"]
    backed_up, created = [], []
    try:
        for rel in todo:
            dest = dest_root / rel
            if dest.exists() or dest.is_symlink():
                backup = backup_dir / rel
                backup.parent.mkdir(parents=True, exist_ok=True)
                if dest.is_symlink():
                    os.symlink(os.readlink(dest), backup)
                else:
                    shutil.copy2(dest, backup)
                backed_up.append(rel)
        for rel in todo:
            src, dest = payload_root / rel, dest_root / rel
            dest.parent.mkdir(parents=True, exist_ok=True)
            existed = dest.exists() or dest.is_symlink()
            if src.is_symlink():
                tmp = dest.with_name(dest.name + ".afo-new")
                if tmp.exists() or tmp.is_symlink():
                    tmp.unlink()
                os.symlink(os.readlink(src), tmp)
                os.replace(tmp, dest)
            else:
                fd, tmp_name = tempfile.mkstemp(dir=str(dest.parent),
                                                prefix=".afo-new-")
                try:
                    with os.fdopen(fd, "wb") as out, open(src, "rb") as inp:
                        shutil.copyfileobj(inp, out)
                    # Preserve mode, never setuid/setgid.
                    os.chmod(tmp_name, src.stat().st_mode & 0o777)
                    os.replace(tmp_name, dest)
                except BaseException:
                    if os.path.exists(tmp_name):
                        os.unlink(tmp_name)
                    raise
            if not existed:
                created.append(rel)
    except BaseException:
        # Roll back: restore backups, remove newly created files.
        for rel in backed_up:
            backup, dest = backup_dir / rel, dest_root / rel
            if dest.exists() or dest.is_symlink():
                dest.unlink()
            dest.parent.mkdir(parents=True, exist_ok=True)
            if backup.is_symlink():
                os.symlink(os.readlink(backup), dest)
            else:
                shutil.copy2(backup, dest)
        for rel in created:
            dest = dest_root / rel
            if dest.exists() or dest.is_symlink():
                dest.unlink()
        raise
    state_dir.mkdir(parents=True, exist_ok=True)
    state = {
        "repo_url": cfg["repo_url"], "branch": cfg["branch"],
        "source_subdir": cfg["source_subdir"], "commit": commit,
        "applied_at": stamp, "files_changed": len(the_plan["changed"]),
        "files_new": len(the_plan["new"]), "backup": str(backup_dir),
    }
    (state_dir / "state.json").write_text(
        json.dumps(state, indent=2) + "\n", encoding="utf-8")
    return state


def report(cfg, commit, the_plan, verbose=False):
    print("Branding source: %s (branch %s, subdir %s)"
          % (cfg["repo_url"], cfg["branch"], cfg["source_subdir"]))
    print("Fetched commit: %s" % (commit or "unknown (local source)"))
    print("Changed: %d  New: %d  Unchanged: %d  Skipped: %d  Rejected: %d"
          % (len(the_plan["changed"]), len(the_plan["new"]),
             len(the_plan["unchanged"]), len(the_plan["skipped"]),
             len(the_plan["rejected"])))
    if verbose:
        for rel in the_plan["changed"]:
            print("  change  %s" % rel)
        for rel in the_plan["new"]:
            print("  new     %s" % rel)
        for rel, why in the_plan["skipped"]:
            print("  skip    %s (%s)" % (rel, why))
        for rel, why in the_plan["rejected"]:
            print("  reject  %s (%s)" % (rel, why))
    print("Debian APT remains the only package/app/system update source; "
          "this channel touches AFO-owned paths only.")


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="Update AFO branding/assets/AFO apps from GitHub "
                    "(Debian packages stay on Debian APT).")
    parser.add_argument("mode", choices=["check", "dry-run", "apply"])
    parser.add_argument("--config", default=DEFAULT_CONFIG)
    parser.add_argument("--root", default="/",
                        help="destination root (default /; for tests)")
    parser.add_argument("--source-dir",
                        help="use a local source tree instead of fetching "
                             "(offline/testing); must contain "
                             "build/common/includes.chroot/")
    parser.add_argument("--yes", action="store_true",
                        help="explicit approval to apply (apply mode)")
    args = parser.parse_args(argv)

    cfg = validate_config(load_config(args.config))
    dest_root = Path(args.root)
    commit = None
    tmp = None
    try:
        if args.source_dir:
            source = Path(args.source_dir)
        else:
            tmp = tempfile.mkdtemp(prefix="afo-branding-")
            source, commit = fetch(cfg, tmp)
        payload = source / "build/common/includes.chroot"
        the_plan = plan(payload, dest_root)
        report(cfg, commit, the_plan, verbose=(args.mode != "check"))
        if args.mode in ("check", "dry-run"):
            print("Read-only: nothing was changed.")
            return 0
        # apply
        if dest_root == Path("/") and os.geteuid() != 0:
            print("apply needs root (try sudo).", file=sys.stderr)
            return 1
        if not the_plan["changed"] and not the_plan["new"]:
            print("Already up to date; nothing to apply.")
            return 0
        if not args.yes:
            answer = input("Apply these AFO branding/app updates? "
                           "Type 'yes' to approve: ")
            if answer.strip().lower() != "yes":
                print("Not approved; nothing was changed.")
                return 1
        state = apply_plan(payload, dest_root, the_plan, commit, cfg)
        print("Applied. Backup of replaced files: %s" % state["backup"])
        print("State recorded in /var/lib/afo/branding-update/state.json")
        return 0
    except (ValueError, subprocess.CalledProcessError,
            subprocess.TimeoutExpired, OSError) as exc:
        print("afo-branding-update: %s" % exc, file=sys.stderr)
        return 1
    finally:
        if tmp:
            shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
