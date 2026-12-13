#!/usr/bin/env python3
"""Generate a local APT repository snapshot of AFO-original packages only.

Layout (suite "trixie", component "main", arches amd64+arm64; the
packages themselves are Architecture: all, so both indexes list them):

  <out>/pool/main/a/<source>/<package>_<version>_all.deb
  <out>/dists/trixie/main/binary-{amd64,arm64}/Packages[.gz]
  <out>/dists/trixie/Release
  <out>/dists/trixie/{InRelease,Release.gpg}   only when signed

Signing policy (docs/security/KEY_ROTATION.md):
  * This tool NEVER generates a key and never reads one from this tree.
  * --sign-key requires --gnupg-home OUTSIDE the repository tree; a
    gnupg home inside the tree is refused, so a private key can never
    be committed by accident through this path.
  * Without --sign-key the snapshot is UNSIGNED. That is the current
    production state: signing waits for Adrian's key-custody decision.
    An unsigned snapshot must never be published as an update source;
    apt will (correctly) refuse it without trusted=yes, which must
    never be shipped in an image.
  * Only the PUBLIC key may enter the tree (packaging/keys/), once
    Adrian has generated the keypair offline under his own custody.

Reproducible: index/Release content depends only on the .deb bytes and
SOURCE_DATE_EPOCH (or --epoch; default: newest .deb mtime is NOT used,
the fixed AFO 0.1 packaging epoch below is, so reruns are identical).
"""
from __future__ import annotations

import argparse
import gzip
import hashlib
import os
import shutil
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SUITE = "trixie"
COMPONENT = "main"
ARCHES = ["amd64", "arm64"]
DEFAULT_EPOCH = 1797107066  # 2026-12-12 packaging date; override via env/flag


def deb_fields(deb: Path) -> dict[str, str]:
    out = subprocess.run(
        ["dpkg-deb", "-f", str(deb)], check=True, capture_output=True, text=True
    ).stdout
    fields, key = {}, None
    for line in out.splitlines():
        if line[:1] in " \t":
            fields[key] += "\n" + line
        else:
            key, _, value = line.partition(":")
            fields[key.strip()] = value.strip()
    return fields


def hashes(data: bytes) -> dict[str, str]:
    return {
        "MD5Sum": hashlib.md5(data).hexdigest(),
        "SHA1": hashlib.sha1(data).hexdigest(),
        "SHA256": hashlib.sha256(data).hexdigest(),
    }


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--debs", default=str(ROOT / "packaging" / "dist"),
                    help="directory containing the built .deb files")
    ap.add_argument("--out", default=str(ROOT / "packaging" / "repo"),
                    help="repository snapshot output directory")
    ap.add_argument("--epoch", type=int,
                    default=int(os.environ.get("SOURCE_DATE_EPOCH", DEFAULT_EPOCH)))
    ap.add_argument("--sign-key", help="key id/fingerprint in --gnupg-home")
    ap.add_argument("--gnupg-home", help="gnupg home OUTSIDE this tree")
    args = ap.parse_args()

    deb_dir, out = Path(args.debs), Path(args.out)
    debs = sorted(deb_dir.glob("afo-*_all.deb"))
    if not debs:
        print(f"no afo-*_all.deb in {deb_dir}; run build-packages.py first",
              file=sys.stderr)
        return 1
    for deb in debs:
        fields = deb_fields(deb)
        if not fields["Package"].startswith("afo-") or fields["Architecture"] != "all":
            print(f"refusing non-AFO or non-arch-all package: {deb.name}",
                  file=sys.stderr)
            return 1

    if args.sign_key:
        if not args.gnupg_home:
            print("--sign-key requires --gnupg-home", file=sys.stderr)
            return 1
        home = Path(args.gnupg_home).expanduser().resolve()
        if home == ROOT or ROOT in home.parents:
            print("refusing: gnupg home inside the repository tree; private "
                  "keys must live outside it (see docs/security/KEY_ROTATION.md)",
                  file=sys.stderr)
            return 1
        if not home.is_dir():
            print(f"gnupg home does not exist: {home}", file=sys.stderr)
            return 1

    if out.exists():
        shutil.rmtree(out)
    stanzas = []
    for deb in debs:
        fields = deb_fields(deb)
        pool_rel = f"pool/{COMPONENT}/a/{fields['Package']}/{deb.name}"
        dest = out / pool_rel
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(deb, dest)
        data = deb.read_bytes()
        h = hashes(data)
        order = ["Package", "Version", "Architecture", "Maintainer",
                 "Installed-Size", "Depends", "Recommends", "Suggests",
                 "Section", "Priority", "Homepage", "Description"]
        lines = [f"{k}: {fields[k]}" for k in order if k in fields]
        lines += [f"Filename: {pool_rel}", f"Size: {len(data)}",
                  f"MD5sum: {h['MD5Sum']}", f"SHA1: {h['SHA1']}",
                  f"SHA256: {h['SHA256']}"]
        stanzas.append("\n".join(lines) + "\n")
    packages = ("\n".join(stanzas)).encode()

    index_files: dict[str, bytes] = {}
    for arch in ARCHES:
        rel = f"{COMPONENT}/binary-{arch}/Packages"
        index_files[rel] = packages
        index_files[rel + ".gz"] = gzip.compress(packages, mtime=args.epoch)
    for rel, data in index_files.items():
        dest = out / "dists" / SUITE / rel
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(data)

    date = datetime.fromtimestamp(args.epoch, timezone.utc).strftime(
        "%a, %d %b %Y %H:%M:%S UTC")
    release = [
        "Origin: All For One",
        "Label: All For One",
        f"Suite: {SUITE}",
        f"Codename: {SUITE}",
        f"Date: {date}",
        f"Architectures: {' '.join(ARCHES)}",
        f"Components: {COMPONENT}",
        "Description: AFO-original packages only. Debian packages and "
        "security updates come from Debian, never from this repository.",
    ]
    for algo in ("MD5Sum", "SHA256"):
        release.append(f"{algo}:")
        for rel in sorted(index_files):
            data = index_files[rel]
            digest = hashlib.new(
                {"MD5Sum": "md5", "SHA256": "sha256"}[algo], data).hexdigest()
            release.append(f" {digest} {len(data):>16} {rel}")
    release_path = out / "dists" / SUITE / "Release"
    release_path.write_text("\n".join(release) + "\n")

    signed = False
    if args.sign_key:
        env = dict(os.environ, GNUPGHOME=str(home))
        base = ["gpg", "--batch", "--yes", "--pinentry-mode", "loopback",
                "--local-user", args.sign_key]
        subprocess.run(base + ["--detach-sign", "--armor", "-o",
                               str(release_path) + ".gpg", str(release_path)],
                       check=True, env=env, capture_output=True, text=True)
        subprocess.run(base + ["--clearsign", "-o",
                               str(release_path.parent / "InRelease"),
                               str(release_path)],
                       check=True, env=env, capture_output=True, text=True)
        signed = True

    for p in sorted(out.rglob("*")):
        if p.is_file():
            os.utime(p, (args.epoch, args.epoch))
    state = "SIGNED" if signed else "UNSIGNED (pending Adrian's key-custody decision)"
    print(f"repository snapshot: {out} [{state}]")
    for p in sorted(q for q in out.rglob('*') if q.is_file()):
        print(f"  {p.relative_to(out)}  {p.stat().st_size} bytes")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
