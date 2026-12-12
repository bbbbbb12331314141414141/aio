# AFO brand updates — future direction (not implemented)

Recorded 2026-12-10 from Adrian's direction. This is a plan only: do not
create a GitHub remote, push anything, or build the updater in this pass.
Branding work comes first.

## The split

AFO has two update channels, and they must stay separate:

| Channel | Covers | Source |
|---|---|---|
| GitHub | AFO branding, themes, wallpapers, login/boot theming, brand assets, AFO app code and configuration | A future AFO GitHub repository |
| Debian APT | All system packages, applications, desktop environment, and environment updates | `trixie`, `trixie-updates`, `trixie-security` |

Rules:

- The GitHub channel covers branding, code, and configuration **only**. It
  must never handle apps, software, or environment updates.
- All system/app/environment updates stay on Debian's APT repositories.
- No custom APT repository for system packages. No shadowing, replacing, or
  forking Debian packages. Debian maintains the packages; AFO maintains only
  its own original branding, themes, configuration, and AFO apps.
- The AFO project goes on GitHub after the branding/apps work is done.
- GitHub-delivered branding/code/config updates must be versioned, verifiable,
  and user-approved before they apply. (Exact verification mechanism is an
  open question — see below.)

## Open questions (for later)

- The GitHub repository owner and name.
- How the updater verifies what it fetches (signing, checksums, tags — to be
  decided before any updater is built).
- How updates are staged, reviewed, and rolled back if a theme or app
  regresses.
- Which parts of the installed system the updater may write to, and how it
  distinguishes AFO-owned files from Debian-owned files.

## Related docs

- `docs/desktop/AFO_BRAND.md` — the shared design system.
- `docs/desktop/AFO_BRAND_AND_APPS.md` — per-app status and wiring steps for
  the next image build (to be written during integration; it should reference
  this document).
- `docs/desktop/AFO_ENVIRONMENT.md` — wallpapers, SDDM theme, GRUB/Plymouth
  splash.
