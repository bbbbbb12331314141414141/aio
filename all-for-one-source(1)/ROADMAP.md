# All For One roadmap

## Milestone 1 — Project initialization

- [x] Create the monorepo structure
- [x] Establish the architecture specification and decision record
- [x] Define shared AMD64/ARM64 package manifests
- [x] Add AMD64 and ARM64 live-build configuration entry points
- [x] Add host checks, scaffold validation, and CI validation
- [x] Add the first AFO system utility (`afo-info`)
- [x] Publish the repository to its permanent Git host (Adrian pushed the source to GitHub `bbbbbb12331314141414141/aio`, `main`, under `all-for-one-source(1)/`, 2026-12-12)

**Exit criterion:** both architecture configurations validate from the same
source tree and shared manifests.

## Milestone 2 — First bootable images

- [x] Build the AMD64 live image on Debian 13
- [x] Build the ARM64 live image on Debian 13 (rebuilt 2026-12-13: `all-for-one-0.1-arm64-arm64.hybrid.iso`, 4,138,563,584 B, SHA-256 `10f4111b…`, 1,833 packages, no Steam, AArch64 launchers, signed shim/grub-efi-arm64; contents verified in squashfs; prior `b68ef992…` preserved in `artifacts/iso-backup/`)
- [ ] Boot both images under QEMU with UEFI firmware (**boot pending for the rebuilt 2026-12-13 ISOs** `901cee90…`/`10f4111b…`; prior AMD64 `823fda44…` booted 2026-12-12 incl. Secure Boot firmware to Welcome; ARM64 boot still NOT proven)
- [x] Record image sizes, package manifests, logs, and SHA-256 hashes (rebuilt 2026-12-13: AMD64 `901cee90…`, 2,559,086,592 B, 2,064 packages, log `artifacts/logs/lb-build-amd64-rebuild2.log` exit 0; ARM64 `10f4111b…`, 4,138,563,584 B, 1,833 packages, log `artifacts/logs/lb-build-arm64-rebuild4.log` SUCCESS; package lists identical to prior manifests; `docs/release/SHA256SUMS`, manifests + SBOMs for both arches)
- [x] Fix boot, display, input, networking, and live-session defects (AMD64 wired rounds 2026-12-11/12: permissions, firewall zone, proxy leak, Plymouth, wallpaper, Shield engine, apt origins, installer startup)
- [x] Verify AMD64 Steam packages (`steam-installer`, `steam-libs`,
  `steam-libs-i386`, i386 Mesa libraries) in the built image manifest

**Exit criterion:** both images reach a usable live session without manual
intervention.

## Milestone 3 — AFO desktop integration

- [ ] Verify Plasma 6/Wayland, SDDM, PipeWire, NetworkManager, and Bluetooth (Plasma/Wayland desktop + SDDM autologin proven live on AMD64; SDDM AFO login screen, PipeWire 1.4.2, NetworkManager 1.52.1, Bluetooth/bluez 5.82 present as packages but NOT verified live; ARM64 desktop not boot-proven)
- [x] Apply AFO branding, wallpaper, panel layout, defaults, and login theme (wired into AMD64 image and boot-proven 2026-12-12; login theme rendering on installed system pending install test)
- [x] Package desktop defaults as `afo-desktop-config` (Phase E 2026-12-12: `afo-branding`/`afo-desktop-config`/`afo-system-config` 0.1.0~alpha.1-1, arch-all, reproducible, no Conflicts/Replaces, temp-root install OK; Phase D/E production wiring now in the rebuilt 2026-12-13 ISOs via `build/common/includes.chroot` — the `.deb`s themselves are not installed packages and the unsigned repo snapshot is not in the images)
- [x] Begin AFO launcher/panel/settings components in Qt 6/QML (Welcome/Store/Files/Settings/Shield launchers wired and boot-proven on AMD64, AArch64 launchers verified in ARM64 image; panel is Debian Plasma's panel with AFO defaults, not a custom AFO panel)

**Exit criterion:** both architectures boot into a recognizable AFO desktop.

## Milestone 4 — AFO system services

- [x] Expand `afo-info` into the diagnostics interface (Phase D 2026-12-12, tested; Phase D tools now in the rebuilt 2026-12-13 ISOs, squashfs-verified)
- [x] Design `afo-daemon` with a narrow, polkit-mediated D-Bus API (Phase D design + prototype core, dry-run only, no D-Bus binding yet; shipped in the rebuilt ISOs **disabled** — prototype, no D-Bus binding, no `afo-daemon` user yet)
- [x] Add hardware detection and driver/firmware reporting (`system/afo-hardware/afo-hardware-report`, tested; strategy in `docs/hardware/HARDWARE_STRATEGY.md`)
- [x] Prototype AFO Update on top of APT with history and rollback hooks (Phase D prototype, now in the rebuilt ISOs; apply refuses — not a working updater yet)
- [x] Add release-upgrade pre-flight checks (`system/afo-update/afo-upgrade-preflight`, tested; path in `docs/development/UPGRADE_PATH.md`)
- [x] Add system health checks (`system/afo-recovery/afo-health`, tested; support lifetime in `docs/development/SUPPORT_LIFETIME.md`)
- [x] Wire unattended security updates (`unattended-upgrades` in the image manifests + AFO policy drop-ins; security origin only, no auto-reboot; live install of an update not yet proven)
- [x] Implement the upgrade snapshot helper (`afo-upgrade-snapshot`) and the backup-marker writer (Phase D, tested; now in the rebuilt ISOs)
- [ ] Test the Trixie → Forky in-place upgrade in QEMU after Forky freezes (Forky not frozen, freeze TBA, checked 2026-12-12)

**Exit criterion:** AFO has functioning, tested system-management components.

## Milestone 5 — Installer and package infrastructure

- [ ] Complete and test the Calamares installer configuration (configuration completed and GUI proven through partition/mount/unpackfs start 2026-12-12; full install + reboot test blocked by host memory after host restart interrupted attempt 1 at 8% and two memory-guard retries never reached a safe guest size)
- [ ] Build the first signed repository snapshot for AFO-original packages only (unsigned snapshot built + signing tooling test-proven with an ephemeral key; production signing pending Adrian's offline key custody)
- [x] Package `afo-branding`, `afo-desktop-config`, and `afo-system-config` (Phase E 0.1.0~alpha.1-1 arch-all .debs, reproducible; maintainer email placeholder `maintainer@example.invalid`)
- [ ] Create and maintain the AFO-owned-files inventory (`/var/lib/afo/owned-files.txt`) at install time (generator built Phase D; not wired into Calamares install yet)
- [ ] Test install, first boot, update, and reboot in QEMU for both arches (AMD64 install completion blocked by host memory; ARM64 pending)
- [x] Branding/assets update channel implemented (`afo-branding-update`, GitHub aio main all-for-one-source(1)/, allowlist + approval; unsigned — see docs/development/AFO_BRAND_UPDATES.md)
- [x] Release checksums, package manifest and CycloneDX SBOM generated for AMD64 image (docs/release/, /usr/share/afo/release/)
- [x] Least-privilege systemd sandboxing + polkit actions for AFO services (docs/security/LEAST_PRIVILEGE.md)
- [ ] Define signing-key custody, rotation, revocation, and recovery (documented in docs/security/KEY_ROTATION.md; production key pending Adrian's offline custody — no AFO key generated or committed; Debian keyring is the APT trust root)
- [x] Private vulnerability reporting (GitHub native private vulnerability reporting enabled by Adrian 2026-12-12 on bbbbbb12331314141414141/aio — SECURITY.md; dedicated security@ email optional in addition)
- [ ] Secure Boot enforced-boot test (Debian shim/signed GRUB in image; SB-enforced QEMU/real-hardware proof pending)
- [ ] Installer live tests: LUKS2, Btrfs, dual-boot, failed install (matrix: docs/security/INSTALLER_TEST_MATRIX.md)

**Exit criterion:** AFO installs from live media and updates from signed
metadata.

## Milestone 6 — Alpha 0.1

- [ ] Validate desktop stability, networking, audio, and package operations
- [ ] Publish checksums, manifests, known issues, and source tags (prep updated 2026-12-13 for rebuilt ISOs `901cee90…`/`10f4111b…`: `docs/release/` SHA256SUMS/manifests/SBOMs/KNOWN_ISSUES.md/ALPHA_0.1_PREP.md ready; boot of new ISOs pending; not tagged/published)
- [ ] Publish internal AMD64 and ARM64 Alpha 0.1 images (both ISOs rebuilt 2026-12-13 with Phase D/E wiring in-image; not published/uploaded; boot of new ISOs + full install unproven)

**Exit criterion:** Alpha 0.1 is bootable and installable on supported
virtual hardware. This is an engineering alpha, not a production release.

## Later releases

| Release | Purpose |
|---|---|
| 0.2 Alpha | Desktop integration |
| 0.3 Alpha | AFO system utilities |
| 0.5 Beta | Installer and package infrastructure |
| 0.8 Beta | Hardware compatibility and security testing |
| 0.9 RC | Release candidate |
| 1.0 Stable | First public production release |
