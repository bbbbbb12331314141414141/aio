# Security policy

All For One is pre-alpha software. Do not use it as a production operating
system yet.

Security-sensitive areas include installer partitioning and encryption,
package signing, update delivery, privileged D-Bus services, Secure Boot,
firmware handling, and recovery tooling.

Before public distribution, AFO must provide:

- a private vulnerability-reporting address;
- signed APT repository metadata and a documented key-rotation process;
- release checksums and package manifests;
- an SBOM or equivalent package inventory for release images;
- Secure Boot testing with Debian shim/GRUB/kernel signing;
- installer tests for LUKS2, Btrfs, ext4, dual-boot, and failed installs;
- least-privilege systemd units and polkit rules for AFO services.

Never commit private signing keys, passwords, tokens, or recovery secrets.
