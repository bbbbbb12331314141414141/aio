# Architecture decision record

## ADR-001: Debian 13 foundation

Use Debian 13 (Trixie) rather than Ubuntu or a from-scratch userland. Debian
supports AMD64 and ARM64, provides Plasma 6, and gives AFO a stable,
security-maintained base without an intermediate derivative layer.

## ADR-002: ext4 default, Btrfs option

ext4 is the initial installer default for reliability and broad tooling.
Btrfs is a supported option and the preferred filesystem for snapshot-based
recovery once installer, bootloader, and rollback tests pass on both arches.

## ADR-003: Calamares before a custom installer

Use Calamares for the live installer initially. Build AFO configuration and
branding first; replace the installer only after the install/recovery flows
are understood and tested.

## ADR-004: Debian maintains the packages

Debian maintainers maintain the kernel, base system, KDE Plasma, drivers,
firmware packaging, and applications. AFO does not fork, patch, rebuild, or
replace Debian packages. Installed systems receive updates directly from
Debian `trixie`, `trixie-updates`, and `trixie-security`.

AFO maintains only AFO-original components and configuration, such as
branding, desktop defaults, `afo-info`, and later AFO services. Those may be
published in a small signed AFO repository. If a Debian package needs a fix,
AFO reports or contributes the fix upstream to Debian and uses configuration
workarounds meanwhile rather than maintaining a fork.

## ADR-005: UEFI first

UEFI is the supported boot path for Alpha. AMD64 legacy BIOS and non-UEFI
ARM boards require separate profiles and tests before support is claimed.

## ADR-006: GPL direction for original code

Original AFO code should be GPL-3.0-or-later unless a component documents a
compatible exception. Upstream components retain their own licences.
