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

## AFO repository signing key (Milestone 5 packaging; key not yet created)

`packaging/` now builds the AFO-original packages (`afo-branding`,
`afo-desktop-config`, `afo-system-config`) and can generate a local APT
repository snapshot of those packages only
(`packaging/make-repo-snapshot.py`). **That snapshot is currently
unsigned, unpublished, and not referenced by any image** — the statement
above ("no custom APT repository", Debian is the only trust root) remains
true until Adrian completes the custody steps below. An unsigned
snapshot must never be published or used with `trusted=yes`.

### Custody (Adrian's decision and action)

- Adrian generates the keypair **offline on his own machine** (ed25519
  sign-only subkey under a certify-only primary, or a hardware token),
  with a strong passphrase. No agent/build VM generates the production
  key: a trust root Adrian does not custody is worse than none. The
  signing tooling refuses a gnupg home inside this tree and never
  generates keys; it was verified end-to-end with an ephemeral
  throwaway key only.
- Private key + revocation certificate: two offline backups in separate
  places (e.g. encrypted USB + printed/paperkey), never in git, the ISO,
  CI, this workspace, or any zip. Passphrase stored separately from the
  key backups.
- Only the public key enters the tree, at
  `packaging/keys/afo-archive-keyring.gpg`, with fingerprint, creation
  and rotation dates recorded in `packaging/keys/README.md`, here, and
  in `SECURITY.md`. In an image it would ship at
  `/usr/share/keyrings/afo-archive-keyring.gpg` and be referenced with
  `signed-by=` on the AFO source only — never in
  `/etc/apt/trusted.gpg.d/`, so it can sign AFO-original packages and
  nothing else. (This supersedes "adds keyrings of its own" above only
  from the moment Adrian approves that image change.)
- Signing a snapshot:
  `python3 packaging/make-repo-snapshot.py --sign-key <FPR> --gnupg-home <outside-tree>`
  produces `InRelease` + `Release.gpg`; verify with apt against a temp
  root and the public key before publishing anywhere.

### Rotation (planned, e.g. every 2 years or on maintainer change)

1. Generate the successor keypair offline as above.
2. Ship a release/image whose keyring contains **both** public keys
   (dual-key window) and publish the new fingerprint in SECURITY.md.
3. Sign new snapshots with the new key; keep the old key able to verify
   already-published snapshots during the window.
4. Next release: remove the old public key from the keyring; retire
   (do not delete until backups are confirmed) the old private key.

### Revocation / compromise

1. Publish the pre-generated revocation certificate and a SECURITY.md
   notice naming the compromised fingerprint; treat every snapshot
   signed by it as untrusted immediately.
2. Ship a new image/keyring without the compromised key and with a
   successor key (rotation steps, compressed); re-sign the repository
   snapshot with the successor.
3. Users on old images have no in-band channel to learn of the
   revocation — they must update the image/keyring out of band. This
   limit is why the key must be offline and why the AFO repository only
   ever carries AFO-original packages: Debian security updates are
   unaffected by an AFO key compromise.

### Recovery (lost key, no compromise suspected)

- Restore the private key from an offline backup, verify the
  fingerprint against `packaging/keys/README.md`, and re-sign the
  current snapshot; no user action needed.
- If all backups are lost: the key is unrecoverable by design. Follow
  rotation with a new key and a dual-key window is impossible (old key
  cannot sign the transition), so ship a new image with the new keyring
  and announce the fingerprint change in SECURITY.md; old snapshots
  remain verifiable with the old public key but nothing new can be
  signed with it.
