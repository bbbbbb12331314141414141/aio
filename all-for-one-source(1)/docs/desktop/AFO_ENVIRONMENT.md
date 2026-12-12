# All For One — Environment Remaster

Custom desktop environment art for All For One: wallpapers, login screen,
and boot splash. Hero-academy-**inspired** only — bold comic energy,
starburst/shield emblem, dynamic diagonals, halftone dots. All artwork is
original; no copyrighted images, characters, logos, character names,
episode art, or catchphrases from any existing franchise.

Palette (from `desktop/afo-brand/tokens.json`, the single source of
truth): navy `#0B1E3A`, navyDark `#071426`, hero red `#E63946`, green
`#2ECC71`, gold `#FFC53D`, white `#F5F7FA`, muted `#9FB3C8`.

Debian owns the packages: this remaster adds **theme/config/art files
only**. It does not fork, patch, rebuild, replace, or shadow any Debian
package, adds no custom APT repo, and stays on Debian's `trixie` /
`trixie-updates` / `trixie-security` repositories.

## What was built

### 1. Wallpapers — `desktop/afo-brand/wallpapers/`

| File | Description |
|---|---|
| `afo-hero-dark.svg` / `.png` | **Default.** Dark navy, red/green/gold diagonal starburst behind the large shield emblem, halftone dots, "ALL FOR ONE / DEBIAN · KDE PLASMA" wordmark. |
| `afo-hero-light.svg` / `.png` | Light variant: pale `#F5F7FA` field, same motif, navy wordmark. |
| `afo-subtle.svg` / `.png` | Subtle abstract: dark navy, faint diagonal texture and halftone dots, small dimmed emblem, quiet wordmark. |
| `README.md` | Default-wallpaper choice and re-render instructions. |

All PNGs are rendered from the SVGs at 1920×1080 with `rsvg-convert`
(librsvg 2.58). SVGs are the source of truth. All three PNGs were
viewed and confirmed to render as designed (one fix applied during
verification: the emblem `<g>` was initially rendered twice — once at
the origin — and is now correctly wrapped in `<defs>`).

**Default wallpaper: `afo-hero-dark.png`.** It matches the default dark
Plasma theme, the emblem and starburst stay legible under windows, and
the wordmark sits lower-left where the panel and launcher leave it
visible.

### 2. SDDM login theme — `desktop/afo-sddm/afo/`

| File | Purpose |
|---|---|
| `Main.qml` | Centered login card (emblem, wordmark, user picker, username/password fields, session selector, red Login button), clock/date top-left, Suspend/Reboot/Shutdown pills bottom-right. |
| `theme.conf` | `background=background.png`, panel opacity, clock/session toggles. |
| `metadata.desktop` | Theme metadata. |
| `background.png` | Hero-dark wallpaper (1920×1080). |
| `afo-emblem.png` | Shield emblem, rendered PNG (256×256). PNG, not SVG: the greeter may run without QtSvg. |
| `afo-emblem.svg`, `afo-wordmark.svg` | Brand-asset copies, kept as sources. |
| `preview.png` | Real screenshot of the theme under `sddm-greeter --test-mode` (Xvfb, 1920×1080). |
| `../README.md` | Theme notes, verification, and known limits. |

**Verified by a real render** (not just a syntax check): `qmllint`
parses `Main.qml` with no errors, and `sddm-greeter --test-mode` loads
it with a clean log. Two real bugs were found and fixed during that
test: `TextBox`/`PasswordBox` have no `placeholderText` property in
SDDM's components, and the greeter on the test host cannot decode SVG,
so the emblem is a PNG. See `desktop/afo-sddm/README.md` for the full
list of limits (user list / session selector / power buttons only appear
when applicable; no keyboard-layout selector — SDDM's `ComboBox`
delegate cannot display the plain string list `keyboard.layouts`;
actual login never exercised — test mode has no PAM/daemon backend).

### 3. Boot splash — `desktop/afo-boot/`

**GRUB theme** (`desktop/afo-boot/grub/`):

| File | Purpose |
|---|---|
| `theme.txt` | GRUB theme: boot menu (left, 6%/14%/44%/58%), hero-red selected-item style, timeout progress bar, footer labels. Unifont. |
| `background.png` | Hero-dark wallpaper with the wordmark painted over (the GRUB menu, timeout bar, and footer occupy the lower-left) and the left band darkened for menu contrast. |
| `debian.png`, `gnu-linux.png`, `gnu.png` | Class icons — the AFO shield emblem (48×48). |
| `os.png`, `efi.png` | Original generic monitor / chip icons (48×48). |
| `select_*.png` (9) | Hero-red 9-slice pixmap for the selected menu item. |
| `terminal_box_*.png` (9) | Navy 9-slice pixmap for the GRUB command-line box. |
| `preview-grub.png` | Mock render of the GRUB screen (PIL composite, not a real GRUB screenshot). Viewed; menu, progress bar, and footer are legible and clear of the wordmark. |

**Plymouth splash** (`desktop/afo-boot/plymouth/`):

| File | Purpose |
|---|---|
| `afo.plymouth` | Theme descriptor (module `script`). |
| `afo.script` | Script-plugin animation: emblem fades in with boot progress; 24 red segments light up left to right below it. Progress-driven only, no wall-clock dependency. |
| `background.png` | Clean boot field (hero art, no emblem/wordmark — the script draws its own emblem), darkened ~22%. |
| `emblem.png` | Shield emblem (256×256). |
| `bar-segment.png` | One red progress segment (28×12). |
| `DESIGN.md` | Full design doc: animation, file list, enablement, status. |
| `preview-plymouth.png` | Mock render at ~45% progress (PIL composite, not a Plymouth screenshot). Viewed; emblem sits on the starburst convergence, bar below it. |

## File inventory

```
desktop/afo-brand/wallpapers/
  afo-hero-dark.svg/.png  afo-hero-light.svg/.png  afo-subtle.svg/.png
  README.md
desktop/afo-sddm/
  README.md
  afo/
    Main.qml  theme.conf  metadata.desktop  background.png
    afo-emblem.png  afo-emblem.svg  afo-wordmark.svg  preview.png
desktop/afo-boot/
  grub/
    theme.txt  background.png  preview-grub.png
    debian.png  gnu-linux.png  gnu.png  os.png  efi.png
    select_*.png (9)  terminal_box_*.png (9)
  plymouth/
    afo.plymouth  afo.script  DESIGN.md
    background.png  emblem.png  bar-segment.png  preview-plymouth.png
docs/desktop/
  AFO_ENVIRONMENT.md  (this file)
```

## Wiring steps for the next image build

These steps are **not** done yet — they belong to the next image build.
They only add files and Debian-package selections; no Debian package is
modified. (Do not run them while an `lb build` is in progress.)

### Wallpapers

1. Ship the PNGs: copy `desktop/afo-brand/wallpapers/*.png` to
   `build/common/includes.chroot/usr/share/wallpapers/afo/`.
2. Set the Plasma default wallpaper to
   `/usr/share/wallpapers/afo/afo-hero-dark.png` via the Plasma defaults
   (the mechanism the image uses for desktop defaults — e.g. a
   `plasma-org.kde.plasma.desktop-appletsrc` / look-and-feel default in
   the branding hook or an `afo-*` config package). The light and subtle
   variants ship alongside as user-selectable alternates.

### SDDM theme

1. Copy `desktop/afo-sddm/afo/` to
   `build/common/includes.chroot/usr/share/sddm/themes/afo/`.
2. Select it in `build/common/includes.chroot/etc/sddm.conf.d/afo.conf`:
   ```ini
   [Theme]
   Current=afo
   ```
   (Or extend the existing `0100-afo-branding.hook.chroot`, which already
   enables `sddm.service`, to write this file.)

### GRUB theme

1. Copy `desktop/afo-boot/grub/` to
   `build/common/includes.chroot/usr/share/grub/themes/afo/`.
2. In the image's `/etc/default/grub` (via `includes.chroot`):
   ```sh
   GRUB_THEME="/usr/share/grub/themes/afo/theme.txt"
   ```
   then `update-grub` runs as part of the normal install/boot flow.
   Note: the theme is for the installed system's GRUB; the live ISO's
   own boot menu is driven by live-build's bootloader config and is a
   separate step if the live menu should match.

### Plymouth theme

1. Copy `desktop/afo-boot/plymouth/` to
   `build/common/includes.chroot/usr/share/plymouth/themes/afo/`.
2. Enable it (extend `0100-afo-branding.hook.chroot` or a first-boot
   step):
   ```sh
   plymouth-set-default-theme afo
   update-initramfs -u
   ```

## Required Debian packages: already in the image vs new

| Package | Status |
|---|---|
| `sddm` | **Already in the image** (`build/common/packages/desktop.list.chroot`). |
| `plasma-desktop`, `plasma-workspace`, `breeze`, `fonts-noto` | **Already in the image** (desktop list). The SDDM theme uses only these plus the stock SDDM components; no QtSvg dependency (emblem is PNG). |
| `grub-efi-amd64-bin`, `grub-efi-amd64-signed` (amd64) / `grub-efi-arm64-bin`, `grub-efi-arm64-signed` (arm64) | **Already in the image** (architecture lists; `--bootloaders grub-efi`). `grub-common` comes with them. No new package. |
| `plymouth` | **New.** Not in any package list yet. Add `plymouth` (Debian trixie) to a package list (e.g. `build/common/packages/desktop.list.chroot`) — the `script` plugin is in the base `plymouth` package; `plymouth-themes` is not needed. |
| Anything else | Nothing. No custom APT repo, no third-party packages. |

## Honest limits

- **Rendered and viewed**: all three wallpapers (1920×1080 PNGs);
  the SDDM theme under a real `sddm-greeter --test-mode` (Xvfb,
  1920×1080, clean log, screenshot in `desktop/afo-sddm/afo/preview.png`);
  GRUB and Plymouth previews as PIL mock composites (viewed).
- **Designed-only, not executed**: the GRUB theme has never been parsed
  by real GRUB (no `grub-mkconfig`/QEMU boot test with the theme); the
  Plymouth script has never run under a real `plymouthd` (needs a
  DRM/KMS console). Both are syntax/design-reviewed only — verify on a
  real boot before calling them done.
- **SDDM, untested paths**: multi-user picker, session selector, power
  buttons on a real daemon-backed system, and an actual login (test mode
  has no PAM backend). The preview shows the single-user test-mode view;
  power-button rendering was confirmed separately with gating forced on.
- **Rendered on Ubuntu, not Debian 13**: the greeter test ran against
  Ubuntu's Qt 5-based SDDM 0.20 (same `SddmComponents 2.0` API as
  Debian 13's Qt 6 SDDM 0.21). Re-verify the SDDM preview on a Debian 13
  host or in the AFO image.
- **Wallpaper default not yet wired**: the files exist; the Plasma
  default, SDDM selection, GRUB theme, and Plymouth enablement are
  wiring steps for the next image build (above), not done in this task.
- **Tooling installed on this host only**: `librsvg2-bin` (rsvg-convert)
  and `sddm` were installed via apt on this dev VM for rendering and
  testing. They are not part of the AFO image and nothing in
  `build/` or `artifacts/` was touched.
