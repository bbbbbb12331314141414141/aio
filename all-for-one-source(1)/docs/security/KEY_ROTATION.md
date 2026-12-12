# Signed metadata and key rotation

## APT: Debian is the trust root (no AFO APT repository)

AFO deliberately has **no custom APT repository**, so there is no AFO APT
signing key to rotate. Trust chain in the image:

1. `debian-archive-keyring` (Debian package) ships Debian's archive keys.
2. apt downloads `InRelease` for `trixie`, `trixie-updates`,
   `trixie-security` over HTTPS and verifies its signature against those
   keys before trusting any package index; packages are then verified
   against hashes in the signed index.
3. Sources are codename-pinned (never `stable`), so a new Debian release
   cannot silently pull the system forward.

### Debian archive key rotation

- Routine rotation arrives as a `debian-archive-keyring` package update
  from Debian itself, verified under the previous key. AFO's job is only
  to keep that package current via normal Debian security updates
  (unattended-upgrades, security origin only).
- If Debian announces a key compromise/revocation: update
  `debian-archive-keyring` from Debian media/official channels first,
  then `apt update` and check for signature failures before installing
  anything else. Never add a third-party key or `trusted=yes` as a
  workaround; a signature failure stops updates until resolved.
- AFO never edits `/etc/apt/trusted.gpg.d/` or adds keyrings of its own.

## Future AFO branding-bundle signing key (not yet introduced)

The GitHub branding channel is currently unsigned (HTTPS + allowlist +
user approval). If/when Adrian introduces bundle signing:

- Generate the keypair offline on Adrian's own machine; the **private key
  never enters git, the ISO, CI, or this workspace** (hardware token or
  encrypted offline storage only).
- Only the public key ships, at `/etc/afo/branding-signing.pub`, with its
  fingerprint recorded in `docs/development/AFO_BRAND_UPDATES.md` and
  `SECURITY.md`.
- Rotation: publish the new public key in an image/release first (dual-key
  verification window), then sign bundles with the new key, then remove
  the old key in the following release.
- Revocation/compromise: remove the compromised public key in a new image,
  publish the revocation in SECURITY.md, and treat bundles signed by it
  as untrusted immediately. Users on old images must update the image —
  there is no in-band revocation channel yet, which is exactly why
  signing is future work, not a claim made today.
