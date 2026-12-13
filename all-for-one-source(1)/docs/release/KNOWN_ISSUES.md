# All For One Alpha 0.1 — known issues

Date: 2026-12-12. This is an engineering alpha, not a production release.
Do not use it as your only system, and do not install it on a disk with
data you cannot lose.

## Images covered

| Arch | File | Size (bytes) | Packages | SHA-256 |
|---|---|---:|---:|---|
| AMD64 | `all-for-one-0.1-amd64-amd64.hybrid.iso` | 2,559,070,208 | 2,064 | `823fda44bbdb26cd91423f22bfaad449822946c4633bcf3299d1381cbb0e1e9e` |
| ARM64 | `all-for-one-0.1-arm64-arm64.hybrid.iso` | 4,138,543,104 | 1,833 | `b68ef99297fa4bc47ecd83e46d45ae7fcb1b287bdf3a4fef87d2dc9434922583` |

Checksums: `docs/release/SHA256SUMS`. Package manifests:
`packages.txt` (AMD64, 2,064), `packages-arm64.txt` (ARM64, 1,833).
SBOMs: `sbom.cdx.json` (2,064 components), `sbom-arm64.cdx.json`
(1,833 components).

Both images are Debian 13 (Trixie) based with KDE Plasma 6.3.6 and
kernel 6.12.121. Debian maintains the kernel, base system, KDE,
drivers, firmware and applications; AFO does not fork, patch, rebuild,
replace, or shadow Debian packages.

## What is proven

- AMD64: QEMU UEFI boot with no key press to the branded desktop /
  Welcome Center, including a boot under Secure Boot firmware
  (Debian shim/signed GRUB) to Welcome. Steam, ClamAV, snapd,
  firewalld, Plymouth and unattended-upgrades are in the image.
- ARM64: image built and its contents verified in the squashfs — all
  five AFO launchers are AArch64 ELF binaries, branding updater and
  config present (GitHub `aio`, branch `main`, folder
  `all-for-one-source(1)/`), release `packages.txt` + SBOM (both
  1,833), polkit policy, AFO Shield/firewall units enabled,
  Calamares, ClamAV, firewalld, snapd, `shim-signed` and
  `grub-efi-arm64-signed` present. No Steam on ARM64 (Debian has no
  native ARM64 Steam client; AFO does not fake one).

## Known issues / not yet proven

1. **Full install unproven.** No complete Calamares install +
   installed-system reboot has finished on either architecture. An
   AMD64 attempt reached unpackfs 8% before a host restart; later
   retries were blocked by host memory. LUKS2, Btrfs, dual-boot and
   failed-install flows are configuration-level only, not live-proven.
2. **ARM64 boot unproven.** The ARM64 ISO is built and
   content-verified, but has not booted: the QEMU run was aborted by
   a host memory guard (MemAvailable fell 1629 → 435 MB). A boot
   script is ready (`artifacts/work/qemu-arm64/boot-arm64-run.py` in
   the build tree; evidence `verification-a2-2026-12-12.md`).
3. **Real hardware untested.** All evidence is QEMU/TCG in a VM.
   No physical AMD64 or ARM64 machine has run these images.
4. **ClamAV live behaviour unproven.** Packages and AFO Shield wiring
   are present, but live signature download, daemon/on-access
   scanning and quarantine have not been proven on a real network.
   Shield is signature-based only; on-access prevention is off by
   default.
5. **Snap live install unproven.** snapd is present; installing a
   Snap in the live/installed system has not been proven.
6. **PipeWire / NetworkManager / Bluetooth live behaviour unproven.**
   Packages are present (PipeWire 1.4.2, NetworkManager 1.52.1,
   bluez 5.82); audio, networking and Bluetooth have not been
   verified live end-to-end.
7. **Unsigned update channels.** The branding/assets updater fetches
   from an unsigned GitHub repository (HTTPS + allowlist + explicit
   approval only; downloads are never executed). The AFO-original
   package repository snapshot is unsigned by design and must not be
   published or added to an image until Adrian creates the offline
   signing key (see `packaging/README.md` and
   `docs/security/KEY_ROTATION.md`). Debian packages and security
   updates come only from Debian's signed APT metadata.
8. **Current ISOs predate the license and Phase D/E work.**
   `LICENSE.md`, the Phase D system tools (`afo-info` diagnostics,
   `afo-daemon` prototype, `afo-update` prototype, snapshot/backup
   helpers, owned-files generator) and the Phase E `afo-*` config
   packages are in source but **not in the current AMD64/ARM64 ISOs**
   until the next rebuild.
9. **Prototypes are prototypes.** `afo-daemon` has no D-Bus binding
   and is dry-run only; `afo-update` apply refuses; the owned-files
   generator is not wired into Calamares install. The Trixie → Forky
   upgrade is untested (Forky is not frozen as of 2026-12-12).
10. **Maintainer placeholder.** Package metadata uses
    `maintainer@example.invalid` until Adrian chooses a real address.
11. **SDDM login screen / installed-system details** (installed GRUB
    theme, first-boot login) remain unverified pending a completed
    install test. BIOS/MBR install is not supported in practice
    (EFI-only layout).
12. **Performance figures from QEMU/TCG** (multi-minute boots) do not
    predict real-hardware performance.

## Security reporting

Use GitHub native private vulnerability reporting on
`bbbbbb12331314141414141/aio` (enabled by Adrian 2026-12-12). See
`SECURITY.md`. Never commit private signing keys, passwords, tokens,
or recovery secrets.
