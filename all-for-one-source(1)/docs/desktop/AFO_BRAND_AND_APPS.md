# AFO brand and apps

All For One's identity: one shared design system, original AFO apps, and a
remastered environment — all AFO-original files. Debian maintains every
Debian package; AFO does not fork, patch, rebuild, replace, or shadow Debian
packages, and the system stays on Debian's `trixie`, `trixie-updates`, and
`trixie-security` repositories.

## Design system — `desktop/afo-brand/`

Single source of truth: `tokens.json` (palette, type scale, spacing, radii)
mirrored by `AFOTheme.qml` (QtQuick singleton, 19 colors, parity-verified).
Components in `components/`: `AFOButton`, `AFOCard`, `AFOHeader`,
`AFOSearchField`, `AFOChip`, `AFOSidebarItem`, `AFOSectionTitle` — all use
`AFOTheme`, no hardcoded colors. Module `AFO.Brand 1.0` (`qmldir`); the
directory must be exposed as `AFO/Brand` on a QML import path (symlink/copy
at packaging time — direct `-import` of the directory does not resolve).

Palette: deep navy `#0B1E3A` / `#071426`, hero red `#E63946`, green accent
`#2ECC71`, gold `#FFC53D`, white `#F5F7FA`, muted `#9FB3C8`.

Original art only. The theme is hero-academy-*inspired*: bold comic-book
energy, starburst/shield emblem, dynamic diagonals, halftone dots. No MHA
characters, logos, character names, episode art, or copyrighted images, and
no MHA catchphrases or names anywhere in the new files. The OS name
"All For One" is the user's own brand. Details: `docs/desktop/AFO_BRAND.md`.

## Apps

| App | Location | Status |
|---|---|---|
| AFO Welcome Center | `desktop/afo-welcome/` | Built, rendered, 10/10 QML tests |
| AFO Store | `desktop/afo-store/` | Built, rendered, 16/16 QML tests + 10/10 backend tests |
| AFO Files | `desktop/afo-files/` | Built, rendered, 41 filesystem checks + 6/6 QML tests |
| AFO Settings (starter) | `desktop/afo-settings/` | Built, rendered, 7/7 QML tests |
| AFO Launcher / Panel / Shell / Notifications / Widgets | `desktop/afo-*/` | Scaffold only (empty dirs from Milestone 1) |

### AFO Welcome Center (`desktop/afo-welcome/`)

Replaces the stock KDE `plasma-welcome` experience. Hero banner (emblem +
wordmark, "Your hero journey starts here."), 5 quick actions, 4 feature
cards, persisted "Don't show again" (`~/.config/afo-welcome/settings.ini`,
`--autostart` exits silently when set). Actions are real or honestly
guarded: Explore closes the window; Install launches Calamares when present;
System info runs `system/afo-info/afo-info.py --json` and shows the result;
Settings tries `systemsettings`/`systemsettings5`/`kcmshell6`; Help renders
`desktop/README.md`. Launcher: small Qt6 C++ host (`launcher/`, CMake) —
Qt 6 ships no `qmlscene`. Run: `./afo-welcome.sh`.

### AFO Store (`desktop/afo-store/`)

An original AFO app, not a Discover fork. 54 curated apps in `apps.json`
(43 Debian, 6 Flatpak, 5 Snap; package names checked against Debian
trixie, Flathub and the Snap Store — e.g. OBS Studio is Flatpak-only,
Luanti not Minetest, Steam is `steam-installer` from contrib, amd64-only;
Snap entries are Chromium, Slack, Telegram, Postman and Zoom, verified on
snapcraft.io 2026-12-11). Category sidebar (9 categories, real filtering),
working search, detail panel with install state. Install state is checked
live (`dpkg-query` / `flatpak info` / `snap list`); install/remove runs
`pkexec apt install|remove`, `flatpak install|uninstall`, or `pkexec snap
install|remove` and re-queries the real state before updating the UI —
nothing is ever shown as installed without confirmation. Flatpak is
first-class: the store checks whether the Flathub remote is configured and
offers an Add Flathub button when it is not; installs refuse up front
with the exact fix when the remote is missing. Snap is first-class the
same way: the store checks whether snapd is present and responding and
offers an Install snapd button when snapd is missing. **Wiring still
needed for the next image build: `snapd` is not in the package manifests
yet** (checked 2026-12-11; `flatpak` is in
`build/common/packages/services.list.chroot` and in the AMD64 image
manifest). On a host without pkexec/Flatpak/snapd the error path is shown
honestly. Launcher: compiled Qt6 host (`src/`, `afo-store.sh`). Run:
`./afo-store.sh`.

### AFO Files (`desktop/afo-files/`)

Custom file manager built for this OS. Sidebar (Home, Documents, Downloads,
Pictures, Music, Videos, This Device), path bar, back/forward/up history,
list/grid views, sort by name/size/date, in-folder search, details panel,
create/rename/delete (freedesktop Trash with `.trashinfo`, or permanent
delete), copy/cut/paste, open with default app. Backend: C++ `FileModel`
(`QAbstractListModel`) — Qt 6.4.2 here has no usable FolderListModel QML
plugin and no `qmlscene`, so the compiled `afo-files-bin` (qmake,
`afo-files.pro`) is the runtime. Verified with a 41-check filesystem
exercise (each operation asserted on disk) and a live xdotool UI drive.
Run: `./afo-files.sh [start-folder]`.

### AFO Settings — starter (`desktop/afo-settings/`)

Appearance (accent picker + dark/light, persisted to
`~/.config/afo/settings.conf` and read back), Wallpaper (lists the real
wallpapers in `desktop/afo-brand/wallpapers/`, records the pick, applies via
`plasma-apply-wallpaperimage` when present), About (live `afo-info --json`),
Network/Sound (no fake toggles — buttons open the real Plasma modules or
report unavailability). Launcher: Qt6 C++ host with `AfoBackend`
(`main.cpp`, CMake). Run: `./afo-settings.sh`.

## Environment remaster

Details: `docs/desktop/AFO_ENVIRONMENT.md`.

- **Wallpapers** (`desktop/afo-brand/wallpapers/`): hero dark (default),
  hero light, subtle abstract — original SVG + 1920×1080 PNG renders.
- **Login screen** (`desktop/afo-sddm/afo/`): original SDDM theme (user
  picker, password field, session selector, power controls, clock/date).
  Rendered via `sddm-greeter --test-mode` under Xvfb; multi-user/session
  paths and real login untested in test mode.
- **Boot screen** (`desktop/afo-boot/`): GRUB theme (`grub/theme.txt` +
  background + icons) and Plymouth theme design (`plymouth/afo.script`,
  emblem fade-in + 24-segment progress bar). Both previews are mock renders
  — neither was parsed by real GRUB nor run under real `plymouthd`; live-boot
  verification is still needed.

## What is Debian-stock vs AFO-original

- **Debian-stock, untouched:** `plasma-welcome` 6.3.4, Plasma Discover,
  KDE Plasma 6, SDDM, GRUB, and all system/application packages. They stay
  as Debian ships them.
- **AFO-original:** everything under `desktop/afo-brand/`, `desktop/afo-
  welcome/`, `desktop/afo-store/`, `desktop/afo-files/`,
  `desktop/afo-settings/`, `desktop/afo-sddm/`, `desktop/afo-boot/`, plus
  `system/afo-info/` and installer branding. AFO ships these as its own
  files; it does not modify the Debian packages.

## Wiring steps for the next image build (NOT applied yet)

Applied after the running ARM64 build finishes. Do not edit
`build/common` or arch manifests while it runs.

1. **Ship the brand + apps as AFO files** (e.g. under
   `/usr/share/afo/` + `/usr/lib/afo/` binaries, or a future `afo-*`
   package): `afo-brand` (exposed as `AFO/Brand` on the QML import path),
   `afo-welcome`, `afo-store`, `afo-files`, `afo-settings`, wallpapers,
   SDDM theme, GRUB/Plymouth themes. Binaries are per-architecture — the
   ARM64 image must rebuild them from source (`launcher/CMakeLists.txt`,
   `afo-files.pro`, `src/`), not copy amd64 binaries.
2. **Desktop entries:** install the `.desktop` files, rewriting `Exec`/`Icon`
   to installed paths (they currently point at the checkout).
3. **Welcome autostart:** install `afo-welcome/etc/xdg/autostart/
   afo-welcome.desktop` and disable the stock `plasma-welcome` autostart
   (do not remove the `plasma-welcome` package).
4. **Wallpaper default:** ship the wallpapers and set the Plasma default to
   `afo-hero-dark.png` via desktop defaults.
5. **SDDM theme:** install the theme to the SDDM themes directory and set
   `Current=afo` in `/etc/sddm.conf.d/`.
6. **GRUB theme:** install the GRUB theme and set `GRUB_THEME` (+ regenerate
   GRUB config). **Plymouth:** add `plymouth` to a package list (only new
   package; `plymouth-themes` is not needed) and run
   `plymouth-set-default-theme afo`.
7. **Qt runtime dependency:** the AFO apps need Qt6 QML at runtime
   (`qml6-module-qtquick`, controls, layouts, svg); confirm these are in
   the image's package lists at wiring time.
8. **Rebuild + retest:** build AMD64 and ARM64 images, boot-test under QEMU
   UEFI, and screenshot each app and the login screen in the live session.

## Future direction — brand updates from GitHub

Recorded in `docs/development/AFO_BRAND_UPDATES.md` (plan only, not built):
after branding/apps work, the AFO project goes on GitHub, and AFO branding,
themes, wallpapers, login/boot theming, brand assets, and AFO app
code/config update from GitHub (versioned, verifiable, user-approved). That
channel covers branding/code/config **only** — apps, software, and
environment updates stay on Debian APT. Open questions: repo owner/name and
how the updater verifies what it fetches.

## Honest limits

- Apps were rendered and exercised under Xvfb on x86_64 (Ubuntu host), not
  in a live Plasma session and not on ARM64. Calamares/Plasma-settings
  launch paths were only exercised as guarded notes (not installed here).
  `afo-info` reports the host OS outside AFO; on the image it reads
  `/etc/afo-release`.
- Store install actions are synchronous (UI blocks during a long `apt
  install`); no `apt update` first. Flatpak and Snap are first-class
  (Flathub remote check + Add Flathub; snapd check + Install snapd),
  but `snapd` is not in the package manifests yet — adding it is a
  documented wiring step for the next image build. A live Snap install
  could not complete on the Ubuntu dev host (squashfs mounts
  unsupported there); re-test it on a machine that allows them.
  Tiles use initial letters, not per-app icons.
- Files: no hidden-file toggle, single selection only, no drag-and-drop or
  thumbnails, Trash is move-only (no restore UI), no copy progress.
  One preview inconsistency observed: in `afo-files-preview.png` the
  Details panel shows Pictures while the Music row is highlighted — the
  details/selection sync needs a follow-up check.
- Settings light mode lightens window/sidebar only; brand cards stay navy.
  Network/Sound panels delegate to Plasma modules.
- GRUB/Plymouth themes are designed-only until a live boot runs them; SDDM
  multi-user/session/login paths untested in test mode.
- Screenshots: `~/workspace/goals/all-for-one-operating-system/files/
  afo-{welcome,store,files,settings}-preview.png`,
  `afo-sddm-preview.png`, `afo-wallpaper-hero-dark.png`.
