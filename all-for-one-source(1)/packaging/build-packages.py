#!/usr/bin/env python3
"""Build the AFO-original .deb packages from their install.tsv manifests.

Monorepo builder (Python stdlib + dpkg-deb; debhelper not required).
Each package under packaging/<name>/ has:
  debian/control, debian/changelog, debian/copyright, debian/rules
  install.tsv   explicit "source<TAB>destination<TAB>mode" rows; sources
                are repo-relative AFO-original files (desktop/, system/,
                build/common/includes.chroot/, or packaging payload/).

Hard rules enforced here (see packaging/README.md):
  * Architecture: all only (QML/assets/config/scripts; no binaries).
  * No Conflicts/Replaces/Breaks against any package, Debian or other.
  * No destination under /usr/local, no /etc/os-release, no apt trust
    material, nothing that shadows a Debian-owned path by design.
  * Destinations are disjoint across the three packages.
  * Reproducible staging: fixed modes, mtimes from the changelog date
    (or SOURCE_DATE_EPOCH), --root-owner-group.
"""
from __future__ import annotations

import argparse
import gzip
import hashlib
import os
import re
import shutil
import subprocess
import sys
from datetime import datetime, timezone
from email.utils import parsedate_to_datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PACKAGES = ["afo-branding", "afo-desktop-config", "afo-system-config"]
FORBIDDEN_DEST_PREFIXES = (
    "/usr/local/",
    "/etc/apt/trusted.gpg.d/",
    "/etc/apt/sources.list",
    "/usr/share/keyrings/",
)
FORBIDDEN_DESTS = {"/etc/os-release", "/etc/plymouth/plymouthd.conf"}


def parse_control(text: str) -> list[dict[str, str]]:
    stanzas, current, key = [], {}, None
    for line in text.splitlines():
        if not line.strip():
            if current:
                stanzas.append(current)
                current, key = {}, None
            continue
        if line[0] in " \t":
            current[key] += "\n" + line
            continue
        key, _, value = line.partition(":")
        current[key.strip()] = value.strip()
    if current:
        stanzas.append(current)
    return stanzas


def changelog_info(pkg: str) -> tuple[str, int]:
    text = (ROOT / "packaging" / pkg / "debian" / "changelog").read_text()
    m = re.match(rf"{re.escape(pkg)} \(([^)]+)\)", text)
    if not m:
        raise SystemExit(f"{pkg}: cannot parse changelog version")
    trailer = re.search(r"^ -- .*  (.+)$", text, re.M)
    epoch = int(os.environ.get("SOURCE_DATE_EPOCH", "0")) or int(
        parsedate_to_datetime(trailer.group(1)).timestamp()
    )
    return m.group(1), epoch


def manifest(pkg: str) -> list[tuple[Path, str, int]]:
    rows = []
    path = ROOT / "packaging" / pkg / "install.tsv"
    for lineno, line in enumerate(path.read_text().splitlines(), 1):
        if not line.strip() or line.startswith("#"):
            continue
        parts = line.split("\t")
        if len(parts) != 3:
            raise SystemExit(f"{path}:{lineno}: expected 3 tab-separated fields")
        src, dest, mode = parts
        if not dest.startswith("/") or ".." in Path(dest).parts:
            raise SystemExit(f"{path}:{lineno}: bad destination {dest!r}")
        if dest in FORBIDDEN_DESTS or dest.startswith(FORBIDDEN_DEST_PREFIXES):
            raise SystemExit(f"{path}:{lineno}: forbidden destination {dest}")
        if not (ROOT / src).is_file():
            raise SystemExit(f"{path}:{lineno}: missing source {src}")
        rows.append((ROOT / src, dest, int(mode, 8)))
    return rows


def check_disjoint() -> None:
    seen: dict[str, str] = {}
    for pkg in PACKAGES:
        for _src, dest, _mode in manifest(pkg):
            if dest in seen:
                raise SystemExit(f"destination {dest} in both {seen[dest]} and {pkg}")
            seen[dest] = pkg


def stage(pkg: str, staging: Path) -> tuple[str, int]:
    version, epoch = changelog_info(pkg)
    stanzas = parse_control((ROOT / "packaging" / pkg / "debian" / "control").read_text())
    if len(stanzas) != 2 or stanzas[1].get("Package") != pkg:
        raise SystemExit(f"{pkg}: debian/control must have Source + Package stanzas")
    src_stanza, bin_stanza = stanzas
    for field in ("Conflicts", "Replaces", "Breaks"):
        if field in bin_stanza:
            raise SystemExit(f"{pkg}: {field} is forbidden (no Debian shadowing)")
    if bin_stanza.get("Architecture") != "all":
        raise SystemExit(f"{pkg}: Architecture must be all")

    if staging.exists():
        shutil.rmtree(staging)
    staging.mkdir(parents=True)
    total = 0
    for src, dest, mode in manifest(pkg):
        target = staging / dest.lstrip("/")
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, target)
        target.chmod(mode)
        total += target.stat().st_size

    doc = staging / "usr/share/doc" / pkg
    doc.mkdir(parents=True, exist_ok=True)
    changelog = (ROOT / "packaging" / pkg / "debian" / "changelog").read_bytes()
    with open(doc / "changelog.gz", "wb") as fh:
        fh.write(gzip.compress(changelog, mtime=epoch))
    shutil.copyfile(ROOT / "packaging" / pkg / "debian" / "copyright", doc / "copyright")
    for f in doc.iterdir():
        f.chmod(0o644)
        total += f.stat().st_size

    debian_dir = staging / "DEBIAN"
    debian_dir.mkdir()
    conffiles = sorted(d for _s, d, _m in manifest(pkg) if d.startswith("/etc/"))
    if conffiles:
        (debian_dir / "conffiles").write_text("\n".join(conffiles) + "\n")
    md5_lines = []
    for f in sorted(p for p in staging.rglob("*") if p.is_file()):
        rel = f.relative_to(staging).as_posix()
        md5_lines.append(f"{hashlib.md5(f.read_bytes()).hexdigest()}  {rel}")
    (debian_dir / "md5sums").write_text("\n".join(md5_lines) + "\n")

    fields = [
        ("Package", pkg),
        ("Version", version),
        ("Architecture", "all"),
        ("Maintainer", src_stanza["Maintainer"]),
        ("Installed-Size", str(max(1, (total + 1023) // 1024))),
    ]
    for field in ("Depends", "Recommends", "Suggests"):
        if field in bin_stanza:
            fields.append((field, bin_stanza[field]))
    fields += [
        ("Section", src_stanza["Section"]),
        ("Priority", src_stanza["Priority"]),
        ("Homepage", src_stanza["Homepage"]),
        ("Description", bin_stanza["Description"]),
    ]
    (debian_dir / "control").write_text(
        "".join(f"{k}: {v}\n" for k, v in fields)
    )
    # Normalize modes regardless of host umask / workspace group perms:
    # directories 0755, DEBIAN metadata 0644 (payload modes set above).
    for p in staging.rglob("*"):
        if p.is_dir():
            p.chmod(0o755)
    staging.chmod(0o755)
    for p in debian_dir.iterdir():
        p.chmod(0o644)
    for p in sorted(staging.rglob("*"), reverse=True):
        os.utime(p, (epoch, epoch))
    os.utime(staging, (epoch, epoch))
    return version, epoch


def build(pkg: str, out_dir: Path) -> Path:
    out_dir.mkdir(parents=True, exist_ok=True)
    staging = out_dir / f".staging-{pkg}"
    version, epoch = stage(pkg, staging)
    deb = out_dir / f"{pkg}_{version}_all.deb"
    subprocess.run(
        ["dpkg-deb", "--build", "--root-owner-group", str(staging), str(deb)],
        check=True, capture_output=True, text=True,
        env=dict(os.environ, SOURCE_DATE_EPOCH=str(epoch)),
    )
    shutil.rmtree(staging)
    return deb


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    sub = ap.add_subparsers(dest="cmd")
    st = sub.add_parser("stage", help="stage one package root (used by debian/rules)")
    st.add_argument("package", choices=PACKAGES)
    st.add_argument("destdir")
    ap.add_argument("--only", choices=PACKAGES)
    ap.add_argument("--out", default=str(ROOT / "packaging" / "dist"))
    args = ap.parse_args()
    check_disjoint()
    if args.cmd == "stage":
        dest = Path(args.destdir)
        if not dest.is_absolute():
            dest = Path.cwd() / dest
        version, _ = stage(args.package, dest)
        print(f"staged {args.package} {version} -> {dest}")
        return 0
    for pkg in [args.only] if args.only else PACKAGES:
        deb = build(pkg, Path(args.out))
        digest = hashlib.sha256(deb.read_bytes()).hexdigest()
        print(f"{deb.name}  {deb.stat().st_size} bytes  sha256:{digest}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
