# Security policy

All For One is pre-alpha software. Do not use it as a production operating
system yet.

## Reporting a vulnerability (private)

Do not open a public issue for a vulnerability.

- **Interim private channel (available now):** GitHub private vulnerability
  reporting on https://github.com/bbbbbb12331314141414141/aio
  (Security tab -> "Report a vulnerability"). Reports there are visible
  only to the repository owner.
- **Private reporting address: PENDING.** AFO must provide a dedicated
  address of the form `security@<domain Adrian controls>`. No such mailbox
  exists in this tree and none is invented here: Adrian must supply/confirm
  the real, monitored address, after which it will be recorded here and in
  the Welcome Center help. Until then, use the GitHub private channel above.

## Trust roots and update lanes

- **Debian APT is the only package source.** AFO has no custom APT
  repository. Package trust comes from Debian's signed `InRelease`
  metadata for `trixie`, `trixie-updates` and `trixie-security`, verified
  by apt against `debian-archive-keyring` in the image. See
  `docs/security/KEY_ROTATION.md`.
- **GitHub branding channel** (`afo-branding-update`) updates only
  AFO-owned branding/assets/themes/AFO apps/config from
  github.com/bbbbbb12331314141414141/aio (`main`, `all-for-one-source(1)/`),
  allowlist-enforced, user-approved, never APT. The repo is unsigned:
  HTTPS + allowlist + approval, not cryptographic signing. See
  `docs/development/AFO_BRAND_UPDATES.md`.

## Release integrity

Every release image ships with SHA-256 checksums, the full package
manifest, and a CycloneDX SBOM (`/usr/share/afo/release/` in-image;
`docs/release/` in the tree). Secure Boot uses Debian's signed
shim/GRUB/kernel chain; test status is recorded in
`docs/development/MILESTONE_2_STATUS.md`.

## Installer and services

Installer test coverage (LUKS2, Btrfs, ext4, dual-boot, failed installs)
and its exact proof level per flow: `docs/security/INSTALLER_TEST_MATRIX.md`.
Least-privilege systemd units and polkit rules:
`docs/security/LEAST_PRIVILEGE.md`.

## Secrets rule

Never commit private signing keys, passwords, tokens, or recovery secrets.
Public keys and checksums only. No private key is generated or stored in
this repository.
