# AFO-owned-files inventory

`system/afo-update/afo-owned-files` generates the inventory content for
`/var/lib/afo/owned-files.txt` — the authoritative list of AFO-original
paths (identity, branding/themes, desktop defaults, AFO apps/config/
state) versus Debian-owned files. `afo-upgrade-preflight` requires the
inventory to exist and be non-empty; the release-upgrade path
(`docs/development/UPGRADE_PATH.md` §2) preserves/re-applies these paths
across a Debian release upgrade.

Policy: Debian maintains kernel/base/KDE/drivers/firmware/apps/security
updates; the inventory claims only AFO-original paths and never a
Debian package's files. APT source files are listed solely so the
upgrade can back them up and rewrite them codename-to-codename.

The generator is read-only by default (prints to stdout), scans an
installed-system root with `--root`, lists only paths that exist there
(missing candidates are commented with `--include-missing`, never
claimed), and discovers installed `afo`/`afo-*` entries under
`usr/share`, `usr/bin`, `usr/sbin`, `usr/lib` and `etc` so new AFO
components are inventoried without editing the candidate list.

## Calamares wiring note (proposed, NOT wired yet)

At install time the inventory must be created inside the target system
so a fresh install passes preflight's `afo-inventory` check. Proposed
wiring, to be added to the Calamares configuration only with an
installer test run (full install + reboot is still unproven — see
ROADMAP Milestone 5):

1. Ship `afo-owned-files` in the image at `/usr/lib/afo/afo-owned-files`
   (packaging step; not done yet).
2. Add a Calamares `shellprocess` job late in the exec sequence (after
   `unpackfs`/package installation and user creation, before
   `umount`), running in the target chroot:

   ```yaml
   # shellprocess@afo-owned-files (proposed)
   dontChroot: false
   timeout: 60
   script:
     - "-/usr/lib/afo/afo-owned-files --root / --output /var/lib/afo/owned-files.txt"
   ```

   The leading `-` (ignore failure) is deliberate for the first wired
   version so an inventory failure cannot brick an install; it must be
   removed once an install test proves the job, because a silently
   missing inventory defeats preflight.
3. Register the job in `installer/calamares/settings.conf` exec
   sequence at that position (not done; installer config untouched by
   this change).
4. Verify after install: `/var/lib/afo/owned-files.txt` exists, lists
   `/etc/afo-release` and the theme paths, and
   `afo-upgrade-preflight` passes its `afo-inventory` check.

Until that wiring lands and is install-tested, the inventory is created
manually/by image build only, and preflight will honestly fail its
`afo-inventory` check on systems where it is absent.
