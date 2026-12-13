# All For One (AFO)

All For One is an independent, Debian-based operating system project for
AMD64 and ARM64. It uses Debian 13 (Trixie), the Linux kernel, systemd, and
KDE Plasma 6 as its initial foundation while AFO owns the desktop identity,
system configuration, services, installer experience, update policy, and
release engineering. Debian maintains the kernel, base system, KDE, and
application packages; AFO does not fork or rebuild them.

> **Status:** Alpha 0.1 preparation (2026-12-12). AMD64 and ARM64 live
> images are built (AMD64 2,559,070,208 B / 2,064 packages, SHA-256
> `823fda44…`, QEMU UEFI + Secure Boot firmware boot to Welcome proven;
> ARM64 4,138,543,104 B / 1,833 packages, SHA-256 `b68ef992…`, contents
> verified but boot not yet proven). Full Calamares install, real-hardware
> testing, and publication are **not** done yet. See `ROADMAP.md` and
> `docs/release/KNOWN_ISSUES.md`.

## Initial technical commitments

- Debian 13 (Trixie) foundation, pinned to a recorded snapshot for releases
- AMD64 and ARM64 as first-class targets from the first image
- KDE Plasma 6 on Wayland, customized into the AFO desktop in stages
- Qt 6/QML for desktop work; Rust, C++, and Python for system components
- APT/dpkg for the core system; Flatpak for sandboxed applications
- ext4 by default initially; Btrfs and LUKS2 as supported installer options
- Debian live-build images and a Calamares-based live installer initially
- Debian-maintained packages and security updates; a small signed AFO
  repository only for AFO-original components and configuration
- QEMU boot/install tests for both architectures before any alpha release
- Steam auto-installed on AMD64 from Debian contrib (`steam-installer`,
  i386 multiarch, Mesa i386 graphics libraries); ARM64 has no native
  Debian Steam client and does not fake one

## Repository map

- `docs/architecture/` — technical specification and architecture decisions
- `build/common/` — shared live-image package manifests and overlay files
- `build/amd64/`, `build/arm64/` — architecture-specific live-build trees
- `desktop/` — AFO shell, panel, launcher, settings, and notifications
- `system/` — AFO services and utilities
- `installer/` — Calamares configuration and branding
- `packaging/` — AFO-original package sources and repository tooling
- `scripts/` — host checks, validation, image preparation, and QEMU helpers
- `tests/` — scaffold and configuration tests

## Start here

```sh
make validate
make test
./scripts/check-host.sh
```

Image builds require a Debian 13 build host (or a Debian 13 VM/container
with the required privileges), live-build, and enough disk space. See
`docs/development/BUILDING.md` before attempting an image build.

## Independence model

AFO does not begin by forking the kernel or rebuilding all of Debian. It
starts as a controlled Debian foundation with an AFO-owned layer above it,
then increases independence where ownership matters: branding, defaults,
desktop components, system services, installer, repositories, signing,
updates, recovery, documentation, and release infrastructure.

## License

AFO-original code, branding, assets, themes, apps, and configuration are
copyright Adrian Michael Vickery and licensed under the All For One
License in `LICENSE.md`: free for personal/non-commercial use, copying,
modification, and sharing with attribution; no commercial use or sale
without prior written permission; no warranty. Debian packages and all
third-party components remain under their own licenses and are not
relicensed by the AFO license.
