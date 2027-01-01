# All For One — Wallpapers

Original artwork for the All For One desktop. Hero-academy-**inspired**
only: bold comic energy, starburst/shield emblem, dynamic diagonals,
halftone dots. No copyrighted images, characters, logos, character names,
episode art, or catchphrases from any existing franchise.

Palette (from `desktop/afo-brand/tokens.json`): navy `#0B1E3A`,
navyDark `#071426`, hero red `#E63946`, green `#2ECC71`, gold `#FFC53D`,
white `#F5F7FA`, muted `#9FB3C8`.

## Files

| File | Description |
|---|---|
| `afo-hero-dark.svg` / `.png` | **Default wallpaper.** Dark navy field, red/green/gold diagonal starburst behind the large AFO shield emblem, halftone dots, "ALL FOR ONE / DEBIAN · KDE PLASMA" wordmark. |
| `afo-hero-light.svg` / `.png` | Light variant: pale `#F5F7FA` field, same motif, navy wordmark. For light Plasma color schemes. |
| `afo-subtle.svg` / `.png` | Subtle abstract: dark navy, faint diagonal texture and halftone dots, small dimmed emblem bottom-right, quiet wordmark. For low-distraction setups. |

All PNGs are rendered from the SVGs at 1920×1080 with `rsvg-convert`
(librsvg 2.58). The SVGs are the source of truth; re-render after any edit:

```sh
for f in afo-hero-dark afo-hero-light afo-subtle; do
  rsvg-convert -w 1920 -h 1080 "$f.svg" -o "$f.png"
done
```

## Default wallpaper

**`afo-hero-dark.png` is the default.** It is the hero look of the
All For One brand: the dark navy matches the default dark Plasma theme,
the emblem and starburst read clearly on a desktop full of windows, and
the wordmark sits in the lower-left where the panel and launcher leave
it visible. The light variant is the alternate for light schemes; the
subtle variant is the alternate for minimal/distraction-free setups.

Wiring (next image build): ship the PNGs under
`/usr/share/wallpapers/afo/` and point the Plasma default wallpaper at
`afo-hero-dark.png` (see `docs/desktop/AFO_ENVIRONMENT.md`).

## Photo wallpaper set (CC0)

18 additional selectable wallpapers (`afo-*.jpg`, 2560×1440) cover
scenery and architecture from cultures and regions worldwide —
traditional Japanese scenery (Chureito Pagoda/Mount Fuji, Fushimi
Inari torii, Arashiyama bamboo grove), South Korea, China, Cambodia,
India, Türkiye, Czechia, Slovenia, Norway, South Africa, the Sahara,
Peru, the Navajo Nation's Monument Valley, New Zealand and an
abstract work — plus nature, city, ocean, desert, aurora and calm,
dark, light, minimal and vibrant options for varied tastes.
Every photo is CC0 1.0 public domain (commercial use and
redistribution in this OS image permitted); see `CREDITS.md` for the
source, photographer and license of each one. They ship as Plasma
wallpaper packages under `/usr/share/wallpapers/AFO*/` and in this
brand directory for the AFO Settings picker. **The default remains
`afo-hero-dark.png`.**
