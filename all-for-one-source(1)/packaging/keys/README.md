# AFO repository public keys

**No production AFO signing key exists yet.** This directory is where the
*public* key will live once Adrian generates the keypair offline under
his own custody (procedure: `docs/security/KEY_ROTATION.md`, "AFO
repository signing key"; summary in `packaging/README.md`).

Rules:

- Only public keys (`afo-archive-keyring.gpg`) and fingerprints are ever
  committed here. Private keys, passphrases, revocation certificates and
  tokens never enter this tree, the ISO, CI, or any zip.
- When the key is created, record here: fingerprint, creation date,
  expiry/rotation date, and where the public key ships in the image
  (planned: `/usr/share/keyrings/afo-archive-keyring.gpg`, referenced
  with `signed-by=` — never `/etc/apt/trusted.gpg.d/`).
- The repository snapshot in `packaging/repo/` is unsigned until then
  and must not be published or used as an update source.
