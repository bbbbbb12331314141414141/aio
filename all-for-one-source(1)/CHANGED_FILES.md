# Changed files — VMware black-screen + safe-graphics fix (2026-12-15)

Unzip into `all-for-one-source(1)/`, remove this file, commit.
Cumulative with the previous VMware-fix entries in this zip.

- `build/common/packages/desktop.list.chroot` — adds Debian `kwin-x11`: default Plasma X11 session had no compositor/WM (only kwin-wayland was listed) = black screen with cursor.
- `build/common/includes.chroot/etc/grub.d/41_afo_safe_graphics` — safe-graphics entry probes newest versioned `/boot/vmlinuz-<version>` + matching initrd (was emitting nonexistent `/boot/vmlinuz`); btrfs `/@` safe.
- `build/amd64/packages/architecture.list.chroot` — adds Debian `open-vm-tools` + `open-vm-tools-desktop`.
- `tests/desktop/test_sddm_greeter.py` — regression tests for all three.
- `docs/release/KNOWN_ISSUES.md` — issue 2d + recovery steps.
- `docs/release/packages.txt`, `docs/release/sbom.cdx.json`, `docs/release/SHA256SUMS` and the `usr/share/afo/release/` copies — regenerated for the rebuilt ISO: 2,566,914,048 B, SHA-256 `4d7c3320746402e3a626cc763399cda5893996adf0e91de806632243de7cfdcc`, 2,076 packages. In-image release copies in that ISO still describe 2,067 (generated pre-build); refreshed copies here land in the next build.
