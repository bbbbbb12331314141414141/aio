#!/usr/bin/env python3
"""Validate the All For One repository scaffold and build manifests."""

from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
REQUIRED = [
    "README.md",
    "ROADMAP.md",
    "docs/architecture/TECHNICAL_SPECIFICATION.md",
    "docs/architecture/DECISIONS.md",
    "build/common/packages/base.list.chroot",
    "build/common/packages/desktop.list.chroot",
    "build/common/packages/services.list.chroot",
    "build/common/packages/installer.list.chroot",
    "build/amd64/packages/architecture.list.chroot",
    "build/arm64/packages/architecture.list.chroot",
    "build/amd64/live-build/auto/config",
    "build/arm64/live-build/auto/config",
    "build/common/bootloaders/grub-pc/config.cfg",
    "system/afo-info/afo-info.py",
    "installer/calamares/settings.conf",
]
FORBIDDEN_PACKAGES = {
    "network-manager-gnome",  # KDE image uses plasma-nm instead
}


def packages(path):
    result = []
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line and not line.startswith("#"):
            result.append(line)
    return result


def main():
    errors = []
    for rel in REQUIRED:
        if not (ROOT / rel).is_file():
            errors.append(f"missing required file: {rel}")

    manifests = list((ROOT / "build").glob("**/*.list.chroot"))
    seen = {}
    for manifest in manifests:
        for package in packages(manifest):
            if package in FORBIDDEN_PACKAGES:
                errors.append(f"forbidden package {package} in {manifest.relative_to(ROOT)}")
            if package.startswith("afo-"):
                errors.append(
                    f"AFO package {package} is in an image manifest before it exists: "
                    f"{manifest.relative_to(ROOT)}"
                )
            seen.setdefault(package, []).append(str(manifest.relative_to(ROOT)))

    amd64 = set(packages(ROOT / "build/amd64/packages/architecture.list.chroot"))
    arm64 = set(packages(ROOT / "build/arm64/packages/architecture.list.chroot"))
    if "linux-image-amd64" not in amd64:
        errors.append("AMD64 manifest lacks linux-image-amd64")
    if "linux-image-arm64" not in arm64:
        errors.append("ARM64 manifest lacks linux-image-arm64")
    if "linux-image-arm64" in amd64 or "linux-image-amd64" in arm64:
        errors.append("architecture manifests contain the wrong kernel package")

    spec = (ROOT / "docs/architecture/TECHNICAL_SPECIFICATION.md").read_text(encoding="utf-8")
    for phrase in [
        "Debian maintains",
        "does not fork, patch",
        "AMD64 and ARM64",
        "KDE Plasma 6",
    ]:
        if phrase not in spec:
            errors.append(f"technical specification lacks required policy: {phrase!r}")

    if errors:
        for error in errors:
            print(f"ERROR: {error}", file=sys.stderr)
        return 1
    print(f"AFO scaffold validation passed ({len(manifests)} package manifests).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
