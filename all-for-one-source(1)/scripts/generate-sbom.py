#!/usr/bin/env python3
"""Generate a CycloneDX SBOM from a live-build .packages manifest.

Usage: generate-sbom.py MANIFEST OUTPUT.json [--arch ARCH]
Manifest lines: name<TAB>version (live-build format). Names without an
explicit :arch suffix take --arch (default amd64, the historical
behaviour); pass --arch arm64 for the ARM64 image so purls are not
mislabelled amd64.
"""
import json, sys
from pathlib import Path

def main():
    args = sys.argv[1:]
    default_arch = "amd64"
    if "--arch" in args:
        i = args.index("--arch")
        default_arch = args[i + 1]
        del args[i:i + 2]
    manifest, out = Path(args[0]), Path(args[1])
    components = []
    for line in manifest.read_text().splitlines():
        if not line.strip():
            continue
        name, _, version = line.partition("\t")
        arch = name.rsplit(":", 1)[1] if ":" in name else default_arch
        base = name.rsplit(":", 1)[0]
        components.append({
            "type": "operating-system" if base.startswith("linux-image") else "library",
            "name": base, "version": version.strip(),
            "purl": "pkg:deb/debian/%s@%s?arch=%s" % (base, version.strip(), arch),
            "properties": [{"name": "afo:maintainer", "value": "Debian"}],
        })
    sbom = {
        "bomFormat": "CycloneDX", "specVersion": "1.5", "version": 1,
        "metadata": {"component": {
            "type": "operating-system", "name": "All For One",
            "version": "0.1",
            "description": "Debian 13 Trixie base; packages maintained by Debian. "
                           "AFO-original branding/apps/config are not Debian "
                           "packages and are inventoried in artwork/ASSET_MANIFEST.md."}},
        "components": sorted(components, key=lambda c: c["name"]),
    }
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(sbom, indent=2) + "\n")
    print("%d components -> %s" % (len(components), out))

if __name__ == "__main__":
    main()
