# AFO Settings — starter surface

System settings app for All For One (Debian 13 Trixie + KDE Plasma 6).
Window: 1000×650, built only from the `afo-brand` components and theme
tokens (`AFOHeader`, `AFOSidebarItem`, `AFOCard`, `AFOButton`,
`AFOSectionTitle`, `AFOChip`, `AFOSearchField`, `AFOTheme`). Plain QtQuick
primitives are used only for controls the brand kit does not provide yet
(accent swatches, wallpaper thumbnails).

Debian maintains all Debian packages; AFO Settings does not install,
fork, patch, or shadow any package. It only writes the user's own config
file and, where the Plasma tools exist, launches them.

## Run

```sh
./afo-settings.sh                     # normal launch
./afo-settings.sh --panel wallpaper   # open on a panel
./afo-settings.sh --panel about --screenshot /tmp/afo-settings-preview.png
```

Qt 6 has no `qmlscene`; the runtime is a small C++ host (`main.cpp` +
`AfoBackend.cpp`, built with CMake) that loads `Main.qml`. The script
builds it into `.build/` on first run or when the sources change (needs
`cmake` plus `qt6-base-dev` / `qt6-declarative-dev` on Debian). The host
stages the brand module at runtime as a symlink under the temp dir
(`<tmp>/afo-qml-imports/AFO/Brand -> desktop/afo-brand/`); the brand
tree itself is never modified.

## Panels

| Panel | Status | What it does |
|---|---|---|
| Appearance | **Real** | Accent picker (Hero Red / Green / Gold / Blue) and dark/light mode. Both write immediately to the config file and are read back on launch. The accent is applied to the preview strip and its check state; the mode switch changes the window/sidebar background. |
| Wallpaper | **Real** | Lists the real wallpapers in `desktop/afo-brand/wallpapers/` (3 hero PNGs + 18 CC0 photo JPGs; see `CREDITS.md` there), lets you pick one, records the choice in the config file, and applies it via `plasma-apply-wallpaperimage` when that tool exists. |
| Network | Real in-app NetworkManager controls (nmcli): status, devices/IP/DNS/gateway, saved connections connect/disconnect/forget, Wi-Fi scan/connect, networking/Wi-Fi toggles. Plasma module remains as advanced route. |
| Sound | Real in-app volume/mute via pactl (PipeWire/Pulse), output list. Plasma module remains as advanced route. |
| About | **Real** | Runs `system/afo-info/afo-info.py --json` through QProcess and shows name, version, architecture, kernel, plus the "Debian maintains system, desktop, and application packages" line. Refresh button re-runs it. |

Header search filters the sidebar categories.

## Config file

Location: `~/.config/afo/settings.conf` (created on first change).

Format — one `key=value` per line, `#` comments:

```ini
# AFO Settings configuration
accent=heroRed
darkMode=true
wallpaper=afo-hero-dark.png
```

Keys: `accent` (`heroRed`|`green`|`gold`|`blue`), `darkMode`
(`true`|`false`), `wallpaper` (file name from the brand wallpaper set).
Unknown keys are preserved when the file is rewritten.

## Verification

```sh
# Lint (qmllint 6.4.2 has type-DB gaps; runtime is authoritative).
# Remaining warnings are the known gaps: "Unqualified access" for the
# AFOTheme singleton and QtTest types in tst_settings.qml.
/usr/lib/qt6/bin/qmllint -I /tmp/afo-qml-imports Main.qml tst_settings.qml

# QML tests under Xvfb (needs the brand import staged first)
mkdir -p /tmp/afo-qml-imports/AFO
ln -sfn "$PWD/../afo-brand" /tmp/afo-qml-imports/AFO/Brand
xvfb-run /usr/lib/qt6/bin/qmltestrunner -import /tmp/afo-qml-imports -input tst_settings.qml

# Real config round-trip + About self-test against the built binary
rm -f ~/.config/afo/settings.conf
AFO_SETTINGS_AUTOTEST=1 xvfb-run ./afo-settings.sh
cat ~/.config/afo/settings.conf

# Rendered screenshot
xvfb-run ./afo-settings.sh --panel appearance --screenshot /tmp/afo-settings-preview.png
```

## Limits (starter)

- Light mode lightens the window and sidebar backgrounds, but the brand
  cards/header stay navy — the brand kit is dark-themed. A light card
  variant belongs in `afo-brand`, not here.
- The chosen accent is used for the preview strip, swatch selection, and
  (via the config) any future app that reads `settings.conf`. Brand
  components hard-code Hero Red for their own highlights, so the accent
  does not recolor the sidebar indicator or buttons yet.
- Network/Sound have no in-app controls; on this host `kcmshell6` is
  absent, so the buttons report that Plasma System Settings is
  unavailable. On AFO (Plasma 6) they open the real modules.
- Wallpaper apply needs `plasma-apply-wallpaperimage`; without it the
  choice is recorded only. Wallpaper listing covers PNG + JPG (hero
  art ships PNG + SVG; the photo set ships JPG). Note: the shipped
  `afo-settings` binary must be rebuilt for JPG listing to take
  effect in the image; the Plasma wallpaper picker lists the photo
  KPackages under `/usr/share/wallpapers/AFO*/` regardless.
- The `.desktop` file's `Exec`/`Icon` point at this checkout; packaging
  must rewrite them to the installed paths.
- `afo-info` reports this host's OS (Ubuntu 24.04 here) when run outside
  AFO; on AFO it reports AFO from `/etc/afo-release`.
