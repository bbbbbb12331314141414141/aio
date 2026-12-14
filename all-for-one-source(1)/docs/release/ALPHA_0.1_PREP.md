# All For One Alpha 0.1 — publication preparation

Date: 2026-12-13 (updated for the rebuilt ISOs). **Preparation only.** Nothing in this document
authorizes tagging, publishing, pushing, or uploading; those are
Adrian's decisions. No tag, release, push, or upload was made while
preparing this file.

## What is ready

- AMD64 ISO (rebuilt 2026-12-13): `all-for-one-0.1-amd64-amd64.hybrid.iso`,
  2,559,086,592 bytes, 2,064 packages, SHA-256 `901cee900e5b50fe9665588bf7374f703aed1a16d69323a175b82e25db3b7c9d`.
  Log `artifacts/logs/lb-build-amd64-rebuild2.log` exit 0; package
  list identical to prior ISO; Steam + signed shim/GRUB in-image.
  **Boot + install proven by Adrian in VirtualBox with EFI
  enabled, 2026-12-13:** live desktop reached, Calamares install
  completed, rebooted into the installed system (filesystem/
  encryption/SDDM-login specifics not reported). Prior
  `823fda44…` boot-proven incl. Secure Boot firmware; preserved
  in `artifacts/iso-backup/`.
- ARM64 ISO (rebuilt 2026-12-13): `all-for-one-0.1-arm64-arm64.hybrid.iso`,
  4,138,563,584 bytes, 1,833 packages, SHA-256 `10f4111bdbbd4983a0b31d0910062f4bc1be87303bd7997c1e603d5ad6449eb4`.
  Log `artifacts/logs/lb-build-arm64-rebuild4.log` SUCCESS
  (rebuild2/3 interrupted by runtime restarts); package list
  identical to prior ISO; no Steam, AArch64 launchers, signed
  shim/grub-efi-arm64. Content-verified; **boot not proven**.
- Both images now contain Phase D/E production wiring:
  LICENSE/SECURITY, afo-update/owned-files/upgrade-snapshot/
  branding-update/info, afo-daemon **disabled** (prototype, no
  D-Bus binding, no afo-daemon user yet), both polkit policies,
  branding config (`aio` `main` `all-for-one-source(1)/`), release
  manifest+SBOM, Shield/firewall (squashfs-verified).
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
- Tests: `make validate` OK (23 manifests), `make test` 174 OK
  (re-run 2026-12-13 during release finalization); wiring worker
  also reported security 38/1 skip, installation 15, boot 5,
  desktop 5.

## Not ready / must be decided before publishing

See `KNOWN_ISSUES.md`. In short: ARM64 boot/install never proven
(AMD64 boot + full install + installed reboot proven by Adrian in
VirtualBox EFI 2026-12-13), real hardware untested, ClamAV/Snap live behaviour
unproven, branding channel and AFO package repo unsigned,
afo-daemon disabled/prototype, maintainer email is the placeholder
`maintainer@example.invalid`.

## Publication checklist for Adrian

1. Decide scope: internal-only alpha, or public download. (The
   rebuild including `LICENSE.md` and Phase D/E wiring is done;
   sizes/hashes/manifests above are the rebuilt ISOs.)
2. Complete (or explicitly waive in writing) the deferred guest
   tests: ARM64 boot + install, LUKS2/Btrfs/dual-boot/
   failed-install matrix. (AMD64 boot, full Calamares install,
   and installed reboot were proven by Adrian in VirtualBox EFI
   2026-12-13.)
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
