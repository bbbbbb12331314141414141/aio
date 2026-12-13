# All For One Alpha 0.1 — publication preparation

Date: 2026-12-12. **Preparation only.** Nothing in this document
authorizes tagging, publishing, pushing, or uploading; those are
Adrian's decisions. No tag, release, push, or upload was made while
preparing this file.

## What is ready

- AMD64 ISO: `all-for-one-0.1-amd64-amd64.hybrid.iso`,
  2,559,070,208 bytes, 2,064 packages, SHA-256
  `823fda44bbdb26cd91423f22bfaad449822946c4633bcf3299d1381cbb0e1e9e`.
  QEMU UEFI boot (incl. Secure Boot firmware) to Welcome/desktop
  proven earlier.
- ARM64 ISO: `all-for-one-0.1-arm64-arm64.hybrid.iso`,
  4,138,543,104 bytes, 1,833 packages, SHA-256
  `b68ef99297fa4bc47ecd83e46d45ae7fcb1b287bdf3a4fef87d2dc9434922583`.
  Built and content-verified; **boot not proven** (host memory).
- Release metadata in `docs/release/`: `SHA256SUMS` (both ISOs),
  `packages.txt` / `packages-arm64.txt`, `sbom.cdx.json` /
  `sbom-arm64.cdx.json`, `KNOWN_ISSUES.md`.
- Source: `LICENSE.md` (Adrian's chosen simple custom non-commercial
  license for AFO-original work; Debian/third-party components stay
  under their own licenses), `SECURITY.md` (GitHub native private
  vulnerability reporting on `bbbbbb12331314141414141/aio`, enabled
  by Adrian 2026-12-12), Phase D system tools and Phase E
  `afo-branding` / `afo-desktop-config` / `afo-system-config`
  0.1.0~alpha.1-1 packages (architecture-all, reproducible, no
  Conflicts/Replaces; repository snapshot unsigned by design).
- Tests at prep time: see the final integration report
  (`make validate`, `make test`).

## Not ready / must be decided before publishing

See `KNOWN_ISSUES.md`. In short: full Calamares install + reboot
unproven, ARM64 boot unproven, real hardware untested, ClamAV/Snap
live behaviour unproven, branding channel and AFO package repo
unsigned, current ISOs predate `LICENSE.md` and Phase D/E (rebuild
needed to include them), maintainer email is the placeholder
`maintainer@example.invalid`.

## Publication checklist for Adrian

1. Decide scope: internal-only alpha, or public download. Decide
   whether to rebuild both ISOs first so the images contain
   `LICENSE.md` and Phase D/E, then re-record sizes/hashes/manifests.
2. Complete (or explicitly waive in writing) the deferred guest
   tests: ARM64 QEMU boot, AMD64 Calamares full install + installed
   reboot, LUKS2/Btrfs/dual-boot/failed-install matrix.
3. Choose a real maintainer email and update `packaging/*/debian/`
   metadata; rebuild the three `.deb`s if you do.
4. Signing key: if the AFO package repository is ever to be
   published, generate the keypair offline under your own custody
   per `docs/security/KEY_ROTATION.md`; never generate or commit a
   production private key on a build VM or in git. Until then keep
   the snapshot unsigned and unpublished.
5. Review `LICENSE.md` wording (it records your chosen terms; it is
   not legal advice) and `KNOWN_ISSUES.md` for anything you want
   reworded before testers see it.
6. Commit the changed-files zip contents into
   `all-for-one-source(1)/` in `bbbbbb12331314141414141/aio`
   (see `CHANGED_FILES.md` inside the zip for the suggested commit
   message), then verify the commit on GitHub.
7. Tag the source locally (instructions below), push the tag only
   when you decide to publish, and attach ISOs + `SHA256SUMS` +
   manifests/SBOMs + `KNOWN_ISSUES.md` to the release. ISOs are not
   in the source/changed-files zips.
8. After publishing, download the published ISOs once and verify
   their SHA-256 against `SHA256SUMS` before announcing.

## Local source-tag instructions (do not run until Adrian decides)

From a checkout of `bbbbbb12331314141414141/aio` with the source
committed, after confirming the commit is the one to tag:

```sh
git status            # must be clean
git log -1 --oneline  # confirm the commit being tagged
git tag -a v0.1.0-alpha.1 -m "All For One Alpha 0.1 (engineering alpha; see docs/release/KNOWN_ISSUES.md)"
git show v0.1.0-alpha.1 --stat
# Only when Adrian decides to publish:
# git push origin v0.1.0-alpha.1
```

Note the source currently lives under `all-for-one-source(1)/` in
that repository; tag the repository commit as-is unless Adrian first
restructures it.
