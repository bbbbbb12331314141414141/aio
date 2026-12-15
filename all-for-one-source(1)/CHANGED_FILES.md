# Changed files — VMware BIOS-mode install fix (2026-12-14)

- build/amd64/packages/architecture.list.chroot — added grub-pc-bin (Debian) so BIOS-mode installs can grub-install --target=i386-pc
- build/common/includes.chroot/etc/calamares/modules/partition.conf — firmware-mode/manual-layout documentation
- build/common/includes.chroot/etc/calamares/modules/bootloader.conf — EFI+BIOS bootloader documentation
- tests/installation/test_calamares_config.py — ESP/GPT defaults, no hardcoded disk device, both GRUB targets regression tests
- docs/release/KNOWN_ISSUES.md — VMware defect, cause, guidance, manual layout; new ISO hash/size/packages
- docs/release/packages.txt, docs/release/sbom.cdx.json, docs/release/SHA256SUMS — regenerated for 2,067-package AMD64 ISO 2510dba3…
- build/common/includes.chroot/usr/share/afo/release/packages.txt, sbom.cdx.json — in-image copies refreshed for next build

Suggested commit message:
Fix VMware BIOS-mode install (add grub-pc-bin) and document manual partition layout
