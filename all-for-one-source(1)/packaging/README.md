# AFO packaging (Milestone 5)

Debian maintains the kernel, base system, KDE, drivers, firmware packaging,
and applications. AFO does not fork, patch, rebuild, replace, or shadow
Debian packages. This directory packages **AFO-original files only** and
generates a local APT repository snapshot containing only those packages.
Debian packages and security updates always come directly from Debian.

## Packages (all `Architecture: all`, version `0.1.0~alpha.1-1`)

QML, assets, configuration and scripts only — no compiled binaries, so
`all` is correct for both AMD64 and ARM64. No package declares
`Conflicts`, `Replaces` or `Breaks` against anything; the builder refuses
to build one that does. File destinations are disjoint across the three
packages (builder-enforced) and never under `/usr/local`.

| Package | Contents |
|---|---|
| `afo-branding` | Brand assets + QML theme components (`/usr/share/afo/afo-brand/`), wallpapers (`/usr/share/afo/wallpapers/`, KDE packages `/usr/share/wallpapers/AFO*/`), Plasma look-and-feel (`org.allforone.desktop`), SDDM theme (`/usr/share/sddm/themes/afo/`), Plymouth theme, GRUB theme, emblem icon, `/etc/afo-release`. Recommends `sddm, plymouth, grub-common`. |
| `afo-desktop-config` | Desktop defaults: `/etc/xdg/{kdeglobals,kded5rc,kded6rc,plasma-…-appletsrc,plasma-welcomerc}`, `/etc/skel/.config/…`, SDDM theme-selection drop-in `/etc/sddm.conf.d/10-afo-theme.conf`, GRUB drop-ins `/etc/default/grub.d/afo-{theme,cmdline}.cfg`. Depends on `afo-branding (= version)`. |
| `afo-system-config` | System config/services/tools: unattended-upgrades drop-ins (`/etc/apt/apt.conf.d/20afo-…`, `51afo-…`), firewall zone/ruleset, systemd units in `/usr/lib/systemd/system/` (`afo-firewall`, `afo-shield-freshclam.{service,timer}`, `afo-shield-onaccess`) + preset `90-afo.preset`, firewall helpers in `/usr/libexec/`, Shield scripts, polkit actions `org.allforone.policy`, `afo-info` (`/usr/lib/afo/afo-info/`), `/usr/bin/afo-health`, `/usr/bin/afo-hardware-report`. Depends `python3`; Recommends `firewalld, nftables, clamav-daemon, clamav-freshclam, unattended-upgrades`. |

All `/etc` files are registered as conffiles. Each package ships
`usr/share/doc/<pkg>/{changelog.gz,copyright}`.

### Deliberately NOT shipped (and why)

- **Live-session-only settings**: SDDM autologin (`User=user` in the
  image's `10-afo.conf`) and screen-lock autolock-off
  (`kscreenlockerrc`, whose own header says the installed-system choice
  is separate). The packaged SDDM drop-in is theme-selection only.
- **`/etc/plymouth/plymouthd.conf`** — that path belongs to Debian's
  plymouth configuration; shipping it would shadow a Debian conffile.
  Theme *selection* stays with the image hook
  (`plymouth-set-default-theme`) until a maintainer-script/alternatives
  approach is decided.
- **`/etc/os-release`** — Debian's (base-files). AFO identity is the
  separate `/etc/afo-release`.
- **AFO app binaries/QML** (Welcome, Store, Files, Settings, Shield GUI)
  and their `.desktop` files/autostart: future `afo-*` app packages
  (compiled, per-architecture), not config packages. The polkit policy
  already references `/usr/local/bin/afo-branding-update`; when that tool
  is packaged it should move to `/usr/bin` and the policy updated in the
  same change.
- **Calamares installer config**: future `afo-installer-config`.
- **`/usr/local/bin` tools** from the image (`afo-health` etc.) move to
  `/usr/bin` in the package — packages must not ship `/usr/local`.

### Source layout

Each package has `debian/{control,changelog,copyright,rules}` plus an
explicit `install.tsv` manifest (source → destination → mode). Sources
are the canonical AFO files in `desktop/` and `system/` where those
exist; some config currently exists only as the wired copy under
`build/common/includes.chroot/` (XDG defaults, apt drop-ins, units,
polkit, wallpaper/look-and-feel packages) and is referenced there until
a coordinator decision moves the canonical copy. Two package-only
payload files live under `packaging/<pkg>/payload/` (SDDM theme drop-in,
systemd preset). This is monorepo packaging, not standalone upstream
tarballs.

Placeholders needing Adrian's decision: maintainer e-mail is
`maintainer@example.invalid` (no real address invented).
`debian/copyright` records Adrian's chosen AFO-NonCommercial license
(see `LICENSE.md` at the tree root).

## Build

```sh
python3 packaging/build-packages.py            # -> packaging/dist/*.deb
python3 packaging/make-repo-snapshot.py        # -> packaging/repo/ (unsigned)
cd packaging/afo-branding && dpkg-buildpackage -us -uc -b   # also works
```

The builder is Python stdlib + `dpkg-deb` (debhelper/lintian were not
available on the build host; `debian/rules` delegates to the builder so
`dpkg-buildpackage` works from a full checkout — verified byte-identical
output for `afo-desktop-config`). Builds are reproducible: fixed modes,
mtimes/`SOURCE_DATE_EPOCH` from the changelog date, `--root-owner-group`;
rebuilding produces identical SHA-256 hashes (test-verified).

## Repository snapshot — UNSIGNED, signing pending Adrian

`make-repo-snapshot.py` generates `pool/` + `dists/trixie/main/
binary-{amd64,arm64}/Packages[.gz]` + `dists/trixie/Release` for the
AFO-original packages only. **The current snapshot is unsigned and must
not be published or added to any image as an update source** (apt
correctly refuses it without `trusted=yes`, which must never ship).

Why unsigned: per `docs/security/KEY_ROTATION.md`, the AFO signing
keypair must be generated offline under Adrian's own custody; no AFO key
exists yet. Generating a production trust root on a build VM that Adrian
does not custody would be worse than none. The signing path is fully
implemented and test-proven with an ephemeral throwaway key (sign →
apt verifies via `signed-by=` → tampered `Release` is rejected); the
tool refuses a gnupg home inside this tree and never generates keys.

To produce the first signed snapshot, Adrian (offline, his machine):

1. Generate the keypair (e.g. `gpg --quick-gen-key` ed25519 sign-only,
   or a hardware token), with a strong passphrase; record the
   fingerprint. Back up the private key + revocation certificate
   offline in two places (see KEY_ROTATION.md).
2. Export **only the public key** to `packaging/keys/afo-archive-keyring.gpg`
   and record its fingerprint in `packaging/keys/README.md`,
   `SECURITY.md` and `docs/security/KEY_ROTATION.md`.
3. Sign: `python3 packaging/make-repo-snapshot.py --sign-key <FPR>
   --gnupg-home <dir-outside-tree>` → adds `InRelease` + `Release.gpg`.
4. Only then may an image ship the public keyring (e.g.
   `/usr/share/keyrings/afo-archive-keyring.gpg`) and a `signed-by=`
   sources entry — a coordinator/image decision, not done here.

Custody, rotation, revocation and recovery procedures:
`docs/security/KEY_ROTATION.md` (AFO repository signing key section).

## Replacing includes.chroot wiring in a future image (coordinator decision)

Not rewired here. When the coordinator chooses, the image build can:

1. Build the three `.deb`s (or fetch them from the signed snapshot) and
   install them in the chroot via live-build `config/packages.chroot/`
   (local `.deb` install) or, once signed+hosted, a `signed-by=` APT
   source plus a package list naming the three packages.
2. Delete the corresponding wired copies from
   `build/common/includes.chroot/` (branding assets/themes/wallpapers,
   XDG/skel defaults, apt drop-ins, units, polkit, tools) so each file
   has exactly one owner; keep live-only files (autologin, screen-lock,
   Calamares, app binaries) in includes until their own packages exist.
3. Keep the hooks that *activate* things packages deliberately don't:
   Plymouth theme selection + initramfs rebuild, service enablement
   (or rely on the shipped preset + `systemctl preset-all` in the
   installer), GRUB config regeneration.
4. Note `scripts/validate.py` currently rejects `afo-*` names in image
   manifests ("before it exists") — that guard needs updating in the
   same change, and the owned-files inventory
   (`/var/lib/afo/owned-files.txt`) can then be generated from
   `dpkg -L` of the three packages.

## Proof level

Built and inspected on the host (`dpkg-deb -c/-f`), installed into a
temp root with `dpkg --root` (all three configure; `python3` dependency
forced only because the temp root is empty), apt-read from the unsigned
snapshot in a temp apt root (test-only `trusted=yes`, amd64+arm64
indexes), signing verified end-to-end with an ephemeral key. Not proven:
lintian cleanliness (unavailable), install on a real AFO image,
service enablement via preset, Plymouth/SDDM/GRUB theme activation from
the packages, or any published/signed repository.
