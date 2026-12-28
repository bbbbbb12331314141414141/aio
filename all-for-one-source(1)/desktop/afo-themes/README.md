# AFO themes (desktop/afo-themes)

Original All For One KDE/Plasma themes, replacing the stock Breeze
Dark/Light defaults. Palette: navy `#0B1E3A`/`#071426`, red
`#E63946`, green `#2ECC71`, gold `#FFC53D`, white `#F5F7FA`, muted
`#9FB3C8`, emblem `afo-emblem`. No Debian package is forked, patched
or shadowed: these are original AFO configuration/theme files; the
Breeze widget style, icon themes and window-decoration engine remain
Debian's and are recolored by the AFO color schemes.

| Source here | Installed (includes.chroot) |
|---|---|
| `color-schemes/AFODark.colors`, `AFOLight.colors` | `/usr/share/color-schemes/` |
| `desktoptheme/AFODark/`, `AFOLight/` (`metadata.json` + `colors`) | `/usr/share/plasma/desktoptheme/` |
| `look-and-feel/org.allforone.desktop/` (dark, default) | `/usr/share/plasma/look-and-feel/` |
| `look-and-feel/org.allforone.light/` | `/usr/share/plasma/look-and-feel/` |

The Plasma desktop themes ship `metadata.json` + a full `colors`
file only: panel/widget SVG artwork falls back to Plasma's default
theme shapes, recolored by the AFO `colors` (no Breeze artwork is
copied). Each look-and-feel package carries `contents/defaults`
(AFO color scheme + desktop theme + icons + wallpaper + KSplash),
`contents/layouts/` (default panel with the Kickoff launcher icon
set to `afo-emblem`) and `contents/splash/Splash.qml` (the Plasma
KSplash session splash — distinct from the Plymouth boot splash).
Defaults for new users: `etc/xdg/kdeglobals` + skel select
`AFODark`/`org.allforone.desktop`, `plasmarc` selects the `AFODark`
desktop theme and `ksplashrc` the AFO splash. AFO Settings >
Appearance switches AFODark/AFOLight (color scheme + desktop theme
+ splash + icons) without resetting the panel layout or wallpaper.

Keep this tree and the `build/common/includes.chroot` copies byte
identical; `tests/desktop/test_afo_themes.py` pins that.
