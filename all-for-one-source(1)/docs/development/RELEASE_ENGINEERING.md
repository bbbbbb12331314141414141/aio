# Release engineering

## Package ownership

Debian maintains the kernel, base system, KDE, drivers, firmware packaging,
and applications. AFO never shadows, forks, patches, or rebuilds a Debian
package. Installed systems track Debian `trixie`, `trixie-updates`, and
`trixie-security`.

AFO maintains only AFO-original packages and configuration. The signed AFO
repository contains only those `afo-*` packages.

## Release inputs

Every image build records:

- Git commit and source tag
- Debian snapshot timestamp used for image assembly
- AMD64 and ARM64 package manifests
- AFO-original package versions
- build host, live-build version, and builder architecture
- image SHA-256 hashes
- QEMU boot and installer test results
- known issues and unsupported hardware

## Signing

Repository and release signing keys are generated and backed up offline.
Ordinary CI does not hold production private keys. Key rotation and
revocation procedures must be tested before the first public release.
