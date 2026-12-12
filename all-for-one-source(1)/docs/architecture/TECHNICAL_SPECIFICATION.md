# All For One — Initial Technical Specification

Status: accepted initial blueprint, 2026-12-10  
Target: Alpha 0.1 bootable and installable on AMD64 and ARM64 virtual hardware

## 1. Product definition

All For One (AFO) is an independent, general-purpose operating system built
on Debian 13 (Trixie). Independence means AFO owns its product identity,
desktop experience, defaults, system services, installer experience, update
policy, recovery design, documentation, and release process. Debian
maintainers maintain the kernel, base system, KDE, drivers, firmware
packaging, and applications. AFO does not fork, patch, rebuild, or replace
Debian packages.

The first meaningful deliverable is two bootable images built from the same
repository and shared manifests: one AMD64, one ARM64. A desktop mockup is
not a substitute for that foundation.

## 2. Fixed initial decisions

| Area | Decision |
|---|---|
| Foundation | Debian 13 (Trixie), recorded snapshot for release builds |
| Architectures | AMD64 and ARM64, both first-class |
| Kernel | Debian Linux kernel packages initially |
| Init | systemd |
| Desktop | KDE Plasma 6, customized in stages into the AFO desktop |
| Display | Wayland with KWin; X11 only as a compatibility fallback if needed |
| Toolkit | Qt 6/QML |
| Languages | Rust and C++ for services/desktop; Python for tooling/prototypes |
| Core packages | APT/dpkg |
| Sandboxed apps | Flatpak |
| Audio | PipeWire + WirePlumber |
| Networking | NetworkManager; BlueZ for Bluetooth |
| Printing | CUPS |
| Firewall | nftables through firewalld policy tooling |
| Filesystem | ext4 default initially; Btrfs supported option |
| Encryption | LUKS2 installer option |
| Boot | UEFI first; GRUB; Debian shim for Secure Boot initially |
| Live images | Debian live-build |
| Installer | Calamares on live media initially; AFO installer later |
| Package maintenance | Debian maintains system/desktop/application packages; AFO maintains only AFO-original components |

## 3. Architecture

```text
AFO desktop
  Shell · launcher · panel · settings · notifications
AFO user experience
  Native applications · software center · update manager
AFO system services
  Diagnostics · hardware · security · recovery · daemon
Debian foundation
  APT/dpkg · systemd · D-Bus · NetworkManager · PipeWire · Mesa
Linux kernel and firmware
Hardware
  AMD64 PCs/laptops · ARM64 UEFI systems · selected ARM boards · VMs
```

Shared code and configuration are the default. Architecture-specific code is
limited to kernel/bootloader packages, firmware, drivers, installer boot
integration, and hardware profiles.

## 4. Why Debian and KDE

Debian provides both target architectures, a stable package base, mature
security maintenance, reproducible-build tooling, live-build, and a large
compatible application archive. KDE Plasma 6 provides a Wayland desktop,
KWin, Qt/QML development, and replaceable shell components. AFO can therefore
spend its original engineering effort on identity, integration, services,
installer, updates, and release quality instead of recreating a kernel,
package manager, compositor, and driver stack at the same time.

## 5. Repository and package strategy

Debian is the package maintainer for the operating system foundation. AFO
consumes Debian packages as published by Debian and does not fork, patch,
rebuild, or replace them. That includes the kernel, systemd, APT/dpkg, Mesa,
KWin, KDE Plasma, PipeWire, NetworkManager, Calamares, firmware packages,
and applications.

Release images are built from a recorded Debian snapshot so a given image is
reproducible. Installed systems are **not** frozen on that snapshot: they
track Debian `trixie`, `trixie-updates`, and `trixie-security` so Debian's
maintainers deliver fixes and security updates directly.

AFO maintains only AFO-original components and configuration, such as
branding, desktop defaults, installer configuration, `afo-info`, and later
AFO services. Those few packages may be published in a small signed AFO
repository with `afo-unstable`, `afo-testing`, and `afo-stable` channels.
The AFO repository must never shadow a Debian package name.

Steam is auto-installed on AMD64 setup through Debian's contrib
`steam-installer` package, with i386 multiarch and Debian Mesa i386
graphics libraries. Debian's installer downloads Valve's actual Steam
client per-user on first launch; AFO does not pre-download Valve's client
into the image or accept Valve's terms for the user. ARM64 has no native
Debian Steam client, so Steam is AMD64-only unless Debian gains a verified
native ARM64 package.

If a Debian package has a bug, AFO reports it to Debian and, where possible,
contributes the fix upstream. AFO may use configuration workarounds, choose a
different Debian package, or wait for Debian's update; it does not maintain a
patched fork.

## 6. Build pipeline

```text
Git commit
  -> validate manifests and configuration
  -> build only AFO-original .deb packages with sbuild
  -> publish them to a staging AFO repository snapshot
  -> prepare shared live-build configuration
  -> build AMD64 image        -> build ARM64 image
  -> QEMU UEFI boot tests     -> QEMU UEFI boot tests
  -> installer tests          -> installer tests
  -> checksums, manifests, logs, SBOM, signed release metadata
```

Native builders are preferred. ARM64 cross-building with QEMU user emulation
is acceptable for early images, but final validation needs native ARM64
hardware or a native builder for performance- and firmware-sensitive work.

Build hosts run Debian 13. Ubuntu's live-build is not the reference toolchain
for AFO release images.

## 7. Desktop strategy

Stage 1 uses Plasma with AFO branding, panel layout, defaults, login screen,
wallpaper, icons, and application selection.

Stage 2 adds AFO-owned launcher, panel, notifications, quick settings, and
settings modules in Qt 6/QML.

Stage 3 replaces shell components only where AFO has a maintained, tested
implementation. KWin and mature KDE frameworks remain unless replacing them
solves a measured product problem.

Priority applications are AFO Settings, AFO Update, AFO Store, AFO Files,
AFO Terminal, AFO Monitor, and AFO Editor. Existing KDE applications remain
the functional baseline until replacements are real and tested.

## 8. Installer, updates, and recovery

Calamares is the initial live installer because it is designed for
distribution live media and supports branded partitioning, LUKS, filesystem,
user, bootloader, and post-install configuration flows. Debian Installer can
be evaluated later for a netinstall image; it is not the fastest path to a
branded KDE live installer.

The installer must support erase-disk, alongside/dual-boot where safe, and
manual partitioning; ext4 and Btrfs; optional LUKS2; UEFI bootloader setup;
user creation; locale/keyboard/timezone; and a clear destructive-action
confirmation. Failed installs must leave logs and must not claim success.

AFO Update initially wraps APT with security-update policy, history,
notifications, package verification, kernel management, and recovery hooks.
Btrfs snapshots are used where the installed filesystem supports them. A/B
transactional system images are a later design option, not an Alpha promise.

## 9. Hardware policy

AMD64 targets UEFI desktops, laptops, and virtual machines. Legacy BIOS is
not an initial release requirement.

ARM64 targets UEFI-capable systems and QEMU `virt` first, then named hardware
profiles. AFO must not claim universal ARM64 compatibility: boot firmware,
device trees, GPU drivers, wireless, storage, and ACPI vary by device. Each
supported board needs a profile, image or installer path, firmware list, and
recorded boot/install test.

## 10. Security model

- Secure Boot through Debian shim, signed GRUB, and signed kernel initially
- LUKS2 option with recovery-key guidance
- nftables/firewalld enabled with a conservative default policy
- signed APT metadata and verified packages
- Flatpak sandboxing for suitable applications
- polkit mediation for privileged desktop actions
- least-privilege systemd services with sandboxing options
- no private keys or secrets in Git or CI artifacts
- documented vulnerability, patch, key-rotation, and revocation processes

## 11. Implementation order

1. Monorepo, specification, shared manifests, validation, CI.
2. AMD64 and ARM64 live images from the same commit.
3. QEMU UEFI boot tests and live-session fixes.
4. Plasma/AFO desktop integration and branding packages.
5. `afo-info`, diagnostics, hardware reporting, daemon design.
6. Calamares installer completion and install/reboot tests.
7. Signed AFO-original package repository and AFO Update prototype.
8. Alpha 0.1 images with checksums, manifests, logs, and known issues.

## 12. Non-goals for Alpha 0.1

- A custom kernel fork
- Forking, patching, rebuilding, mirroring, or replacing Debian packages
- Universal ARM board support
- A finished replacement desktop shell
- Transactional A/B updates
- Production support claims
