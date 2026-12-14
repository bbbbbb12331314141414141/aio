# All For One Alpha 0.1 — known issues

Date: 2026-12-13 (AMD64 boot-to-live-desktop, full Calamares install, and reboot into the installed system proven by Adrian in VirtualBox EFI; ARM64 boot/install pending). This is an engineering alpha, not a production release.
Do not use it as your only system, and do not install it on a disk with
data you cannot lose.

## Images covered

| Arch | File | Size (bytes) | Packages | SHA-256 |
|---|---|---:|---:|---|
| AMD64 | `all-for-one-0.1-amd64-amd64.hybrid.iso` | 2,559,086,592 | 2,064 | `901cee900e5b50fe9665588bf7374f703aed1a16d69323a175b82e25db3b7c9d` |
| ARM64 | `all-for-one-0.1-arm64-arm64.hybrid.iso` | 4,138,563,584 | 1,833 | `10f4111bdbbd4983a0b31d0910062f4bc1be87303bd7997c1e603d5ad6449eb4` |

Checksums: `docs/release/SHA256SUMS`. Package manifests:
`packages.txt` (AMD64, 2,064), `packages-arm64.txt` (ARM64, 1,833).
SBOMs: `sbom.cdx.json` (2,064 components), `sbom-arm64.cdx.json`
(1,833 components).

Both images are Debian 13 (Trixie) based with KDE Plasma 6.3.6 and
kernel 6.12.121. Debian maintains the kernel, base system, KDE,
drivers, firmware and applications; AFO does not fork, patch, rebuild,
replace, or shadow Debian packages.

## What is proven

- Both rebuilt images: contents verified in the squashfs —
  `LICENSE.md`/`SECURITY.md`, `afo-update`, `afo-owned-files`,
  `afo-upgrade-snapshot`, `afo-branding-update`, `afo-info`,
  `afo-daemon` shipped **disabled** (prototype: no D-Bus binding, no
  `afo-daemon` user yet), both polkit policies, branding config
  (GitHub `aio`, branch `main`, folder `all-for-one-source(1)/`),
  release manifest + SBOM, AFO Shield/firewall. Package lists are
  identical to the prior ISOs (AMD64 2,064; ARM64 1,833).
- AMD64: Steam present; shim/GRUB signed. **Boot-proven by Adrian
  in VirtualBox with EFI enabled, 2026-12-13** — Adrian reached
  the live desktop, **completed the Calamares installer, and
  rebooted into the installed system**. Filesystem choice,
  encryption, and SDDM-login specifics were not reported, so no
  claim is made for those details. The prior ISO `823fda44…` also booted
  under QEMU UEFI/Secure Boot firmware to Welcome.
- ARM64: all five AFO launchers are AArch64 ELF binaries,
  `shim-signed` and `grub-efi-arm64-signed` present, no Steam
  (Debian has no native ARM64 Steam client; AFO does not fake one).
  **ARM64 boot remains unproven.**

## Known issues / not yet proven

1. **Install matrix mostly unproven.** One AMD64 Calamares
   install completed and rebooted into the installed system
   (Adrian, VirtualBox EFI, 2026-12-13; filesystem/encryption
   choices not reported). ARM64 install is unproven, and LUKS2,
   Btrfs, dual-boot and failed-install flows remain
   configuration-level only, not live-proven.
2. **UEFI-only images — VirtualBox needs EFI enabled.** Both ISOs
   carry only a UEFI El Torito boot image (`/boot/grub/efi.img`);
   there is no BIOS/isolinux boot image. VirtualBox defaults to
   legacy BIOS mode, where it reports "no bootable media found" —
   observed by Adrian 2026-12-13, then fixed by enabling EFI:
   VM Settings → System → Motherboard → check **Enable EFI
   (special OSes only)**, then start the VM with the ISO attached
   to the optical drive. Secure Boot is not a VirtualBox default
   and is not required. This matches the UEFI-first design.
   A BIOS+UEFI hybrid AMD64 image (syslinux/isolinux alongside
   grub-efi) is prepared in source but NOT in the current ISO;
   it needs a rebuild and both-firmware boot tests before shipping.
   ARM64 boot remains unproven (static structure verified: UEFI
   El Torito image, signed shim/GRUB, kernel/initrd/squashfs
   present; QEMU run aborted by a host memory guard).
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
8. **Phase D/E wiring is in-image, but still prototype-grade.**
   The rebuilt ISOs contain `LICENSE.md`/`SECURITY.md`, the Phase D
   tools and Phase E production wiring (squashfs-verified). The
   Phase E `afo-*` `.deb`s are not installed packages (package lists
   unchanged) and the unsigned AFO repo snapshot is not in the
   images. `afo-daemon` ships disabled (no D-Bus binding, no
   `afo-daemon` user yet).
9. **Prototypes are prototypes.** `afo-daemon` has no D-Bus binding
   and is dry-run only; `afo-update` apply refuses; the owned-files
   generator is not wired into Calamares install. The Trixie → Forky
   upgrade is untested (Forky is not frozen as of 2026-12-12).
10. **Maintainer placeholder.** Package metadata uses
    `maintainer@example.invalid` until Adrian chooses a real address.
11. **SDDM login screen / installed-system details** (installed GRUB
    theme, first-boot login specifics) were not reported from
    Adrian's completed AMD64 install, so they remain unverified in
    detail. BIOS/MBR install is not supported in practice
    (EFI-only layout).
12. **Performance figures from QEMU/TCG** (multi-minute boots) do not
    predict real-hardware performance.

## Security reporting

Use GitHub native private vulnerability reporting on
`bbbbbb12331314141414141/aio` (enabled by Adrian 2026-12-12). See
`SECURITY.md`. Never commit private signing keys, passwords, tokens,
or recovery secrets.
