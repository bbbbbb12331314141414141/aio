# All For One (AFO)

All For One is an independent, Debian-based operating system project for
AMD64 and ARM64. It uses Debian 13 (Trixie), the Linux kernel, systemd, and
KDE Plasma 6 as its initial foundation while AFO owns the desktop identity,
system configuration, services, installer experience, update policy, and
release engineering. Debian maintains the kernel, base system, KDE, and
application packages; AFO does not fork or rebuild them.

> **Status:** Milestone 1 scaffold. The architecture, repository layout,
> shared package manifests, and AMD64/ARM64 live-build configurations are in
> place. Bootable Alpha 0.1 images have **not** yet been built or verified.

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
