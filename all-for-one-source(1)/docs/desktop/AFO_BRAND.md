# AFO Brand — All For One Design System

Shared design tokens, QML components, and original artwork for All For One
desktop apps. Hero-academy-**inspired** only: bold comic-book energy,
starburst/shield emblem, dynamic diagonals, halftone dots.

## Original art only

All artwork in `desktop/afo-brand/assets/` is original work created for All
For One. **Do not** add any copyrighted images, characters, logos, character
names, episode art, or catchphrases from any existing franchise. In
particular, never use any franchise catchphrase or
character name in brand assets, components, or docs.

## Palette

| Token | Hex | Use |
|---|---|---|
| `navy` | `#0B1E3A` | Primary background |
| `navyDark` | `#071426` | Window / sidebar background |
| `navyLight` | `#14305C` | Elevated surface, hover |
| `navyBorder` | `#1E3A5F` | Borders / dividers on navy |
| `heroRed` | `#E63946` | Primary action / hero accent |
| `heroRedDark` | `#D62828` | Hero red pressed state |
| `accentGreen` | `#2ECC71` | Success / accent green |
| `accentGreenDark` | `#1FA855` | Accent green pressed state |
| `gold` | `#FFC53D` | Highlight / warning / star (dark text on gold) |
| `textPrimary` | `#F5F7FA` | Primary text on dark |
| `textMuted` | `#9FB3C8` | Secondary text on dark |
| `textDark` | `#0B1E3A` | Text on gold / green accents |
| `surface` | `#10294D` | Card / panel surface |
| `info` | `#4FA8FF` | Informational accent |

Contrast: white (`#F5F7FA`) text on navy and hero red; dark (`#0B1E3A`)
text on gold and green accents.

## Typography

Font family: `Inter, Noto Sans, DejaVu Sans, sans-serif`; display family
`Archivo Black, Inter, Noto Sans, sans-serif`.

| Token | Size | Weight |
|---|---|---|
| display | 40 | 800 |
| title | 28 | 700 |
| heading | 20 | 700 |
| subtitle | 16 | 600 |
| body | 14 | 400 (bold 700) |
| caption | 12 | 400 |
| small | 11 | 600 |

## Spacing / radii

Spacing: xxs 4, xs 8, sm 12, md 16, lg 24, xl 32, xxl 48.
Radii: sm 6, md 10, lg 16, pill 999.

## Components

In `desktop/afo-brand/components/`, all themed via `AFOTheme` (no hardcoded
colors outside the theme):

- `AFOButton` — primary / secondary / danger / ghost, optional `small`
- `AFOCard` — elevated navy card with optional title
- `AFOHeader` — app title bar: emblem, title, subtitle, search slot
- `AFOSearchField` — pill search input with magnifier icon
- `AFOChip` — pill label/tag, `highlighted` or `gold`
- `AFOSidebarItem` — sidebar navigation row with icon + selected state
- `AFOSectionTitle` — section heading with red accent bar + optional action

## Using the theme in an app

`tokens.json` is the single source of truth; `AFOTheme.qml` mirrors it as a
QtQuick singleton. Keep both in sync when changing a value.

The module is declared in `desktop/afo-brand/qmldir` (`module AFO.Brand`,
singleton `AFOTheme`, plus the seven components above). QML resolves a
dotted module name as a directory path, so expose the brand directory as
`AFO/Brand` on an import path — e.g. symlink or copy it:

```sh
mkdir -p <app-qml-import-path>/AFO
ln -s $PWD/desktop/afo-brand <app-qml-import-path>/AFO/Brand
```

(or add the equivalent path in C++ with
`QQmlEngine::addImportPath`). Then in QML:

```qml
import QtQuick
import AFO.Brand 1.0

Rectangle {
    color: AFOTheme.navy
    AFOButton { text: "Install"; variant: "primary" }
}
```

## Assets

`desktop/afo-brand/assets/` — original SVGs only:

- `afo-emblem.svg` — starburst shield with a bold "1"
- `afo-wordmark.svg` — "ALL FOR ONE" text mark
- `afo-logo.svg` — emblem + wordmark lockup
- `icon-*.svg` — home, folder, download, search, settings, store, info,
  install, back, grid, list, sort, star (24×24, 2px stroke)
