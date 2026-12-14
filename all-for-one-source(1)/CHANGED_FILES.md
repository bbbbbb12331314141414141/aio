# Changed files — cumulative since last commit package

Record Adrian's 2026-12-13 VirtualBox test result (AMD64 ISO
`901cee90…`, EFI enabled: live desktop, Calamares installer
completed, rebooted into the installed system) in the docs, on top
of the earlier UEFI-only/VirtualBox guidance and BIOS+UEFI hybrid
source preparation. Filesystem/encryption/SDDM-login specifics were
not reported and are not claimed. ARM64 boot/install and the
LUKS2/Btrfs/dual-boot/failed-install matrix remain open.

## Files
- `ROADMAP.md` — installer box checked (AMD64 evidence); install-test
  and Alpha boxes updated, ARM64/matrix still open.
- `docs/development/MILESTONE_2_STATUS.md` — install-proven update.
- `docs/release/KNOWN_ISSUES.md` — proven install; VirtualBox EFI guidance.
- `docs/release/ALPHA_0.1_PREP.md` — AMD64 boot/install proven; checklist updated.
- `build/amd64/live-build/auto/config` — BIOS+UEFI hybrid bootloaders (source only, not shipped).
- `build/amd64/packages/architecture.list.chroot` — isolinux/syslinux-common (source only).
- `build/common/bootloaders/isolinux/isolinux.cfg` — BIOS auto-boot timeout.
- `scripts/prepare-live-build.sh` — stage isolinux config (amd64 only).
- `tests/test_scaffold.py` — BIOS+UEFI regression test.

## Suggested commit message
Record AMD64 VirtualBox install proof; document UEFI-only boot and prepare BIOS hybrid

## Apply
Unzip into `all-for-one-source(1)/` in your `aio` clone, remove this
`CHANGED_FILES.md`, then `git add -A`, commit, `git push origin main`.
