# All For One roadmap

## Milestone 1 — Project initialization

- [x] Create the monorepo structure
- [x] Establish the architecture specification and decision record
- [x] Define shared AMD64/ARM64 package manifests
- [x] Add AMD64 and ARM64 live-build configuration entry points
- [x] Add host checks, scaffold validation, and CI validation
- [x] Add the first AFO system utility (`afo-info`)
- [ ] Publish the repository to its permanent Git host

**Exit criterion:** both architecture configurations validate from the same
source tree and shared manifests.

## Milestone 2 — First bootable images

- [x] Build the AMD64 live image on Debian 13
- [ ] Build the ARM64 live image on Debian 13 (paused 2026-12-11: bootstrap+chroot complete, no ISO; resume via `bash artifacts/run-arm64-build.sh` on Adrian's order)
- [ ] Boot both images under QEMU with UEFI firmware (AMD64 done 2026-12-12: GRUB auto-boot, Plymouth splash, branded desktop, no key press; ARM64 pending)
- [x] Record image sizes, package manifests, logs, and SHA-256 hashes (AMD64 wired ISO `b4968360…`, 2,559,016,960 B, 2,064 packages; see `docs/development/MILESTONE_2_STATUS.md`)
- [x] Fix boot, display, input, networking, and live-session defects (AMD64 wired rounds 2026-12-11/12: permissions, firewall zone, proxy leak, Plymouth, wallpaper, Shield engine, apt origins, installer startup)
- [x] Verify AMD64 Steam packages (`steam-installer`, `steam-libs`,
  `steam-libs-i386`, i386 Mesa libraries) in the built image manifest

**Exit criterion:** both images reach a usable live session without manual
intervention.

## Milestone 3 — AFO desktop integration

- [ ] Verify Plasma 6/Wayland, SDDM, PipeWire, NetworkManager, and Bluetooth (Plasma/Wayland desktop + SDDM autologin proven live on AMD64; SDDM AFO login screen, PipeWire, NetworkManager, Bluetooth not yet verified live)
- [x] Apply AFO branding, wallpaper, panel layout, defaults, and login theme (wired into AMD64 image and boot-proven 2026-12-12; login theme rendering on installed system pending install test)
- [ ] Package desktop defaults as `afo-desktop-config`
- [ ] Begin AFO launcher/panel/settings components in Qt 6/QML

**Exit criterion:** both architectures boot into a recognizable AFO desktop.

## Milestone 4 — AFO system services

- [ ] Expand `afo-info` into the diagnostics interface
- [ ] Design `afo-daemon` with a narrow, polkit-mediated D-Bus API
- [x] Add hardware detection and driver/firmware reporting (`system/afo-hardware/afo-hardware-report`, tested; strategy in `docs/hardware/HARDWARE_STRATEGY.md`)
- [ ] Prototype AFO Update on top of APT with history and rollback hooks
- [x] Add release-upgrade pre-flight checks (`system/afo-update/afo-upgrade-preflight`, tested; path in `docs/development/UPGRADE_PATH.md`)
- [x] Add system health checks (`system/afo-recovery/afo-health`, tested; support lifetime in `docs/development/SUPPORT_LIFETIME.md`)
- [x] Wire unattended security updates (`unattended-upgrades` in the image manifests + AFO policy drop-ins; security origin only, no auto-reboot; live install of an update not yet proven)
- [ ] Implement the upgrade snapshot helper (`afo-upgrade-snapshot`) and the backup-marker writer
- [ ] Test the Trixie → Forky in-place upgrade in QEMU after Forky freezes

**Exit criterion:** AFO has functioning, tested system-management components.

## Milestone 5 — Installer and package infrastructure

- [ ] Complete and test the Calamares installer configuration (configuration completed and GUI proven through partition/mount/unpackfs start 2026-12-12; full install + reboot test blocked by host memory after host restart interrupted attempt 1 at 8% and two memory-guard retries never reached a safe guest size)
- [ ] Build the first signed repository snapshot for AFO-original packages only
- [ ] Package `afo-branding`, `afo-desktop-config`, and `afo-system-config`
- [ ] Create and maintain the AFO-owned-files inventory (`/var/lib/afo/owned-files.txt`) at install time
- [ ] Test install, first boot, update, and reboot in QEMU for both arches (AMD64 install completion blocked by host memory; ARM64 pending)
- [x] Branding/assets update channel implemented (`afo-branding-update`, GitHub aio main all-for-one-source(1)/, allowlist + approval; unsigned — see docs/development/AFO_BRAND_UPDATES.md)
- [x] Release checksums, package manifest and CycloneDX SBOM generated for AMD64 image (docs/release/, /usr/share/afo/release/)
- [x] Least-privilege systemd sandboxing + polkit actions for AFO services (docs/security/LEAST_PRIVILEGE.md)
- [ ] Define signing-key custody, rotation, revocation, and recovery (documented in docs/security/KEY_ROTATION.md; no AFO key exists yet, Debian keyring is the APT trust root)
- [ ] Private vulnerability-reporting address (PENDING Adrian confirming a monitored security@ address; GitHub private reporting interim — SECURITY.md)
- [ ] Secure Boot enforced-boot test (Debian shim/signed GRUB in image; SB-enforced QEMU/real-hardware proof pending)
- [ ] Installer live tests: LUKS2, Btrfs, dual-boot, failed install (matrix: docs/security/INSTALLER_TEST_MATRIX.md)

**Exit criterion:** AFO installs from live media and updates from signed
metadata.

## Milestone 6 — Alpha 0.1

- [ ] Validate desktop stability, networking, audio, and package operations
- [ ] Publish checksums, manifests, known issues, and source tags
- [ ] Publish internal AMD64 and ARM64 Alpha 0.1 images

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
