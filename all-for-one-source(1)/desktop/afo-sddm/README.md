# All For One — SDDM Login Theme (`afo`)

Original AFO login theme for Debian's SDDM. Hero-academy-inspired only:
navy field, shield emblem, red/green/gold accents, live clock and date.
No third-party images or franchise material. Palette mirrors
`desktop/afo-brand/tokens.json`.

## Files

| File | Purpose |
|---|---|
| `Main.qml` | The theme. Centered login card (emblem, wordmark, user picker, username/password fields, session selector, red Login button), clock/date top-left, Suspend/Reboot/Shutdown pills bottom-right. |
| `theme.conf` | Theme config: `background=background.png`, panel opacity, clock/session toggles. Exposed to QML as `config.*`. |
| `metadata.desktop` | Theme metadata (name, description, license). |
| `background.png` | The hero-dark wallpaper (1920×1080), copied from `desktop/afo-brand/wallpapers/`. |
| `afo-emblem.png` | Shield emblem rendered at 256×256 — **PNG on purpose**: the greeter may run without QtSvg, so the theme must not depend on SVG image loading. |
| `afo-emblem.svg`, `afo-wordmark.svg` | Sources, kept for reference (copies of the brand assets). |
| `preview.png` | Screenshot of the real theme running under `sddm-greeter --test-mode` on Xvfb at 1920×1080. |

## Verified

- `qmllint` (Qt 6.4): parses with no errors. The remaining warnings are
  unresolved `SddmComponents` imports — expected, since qmllint was run
  without SDDM's QML import path.
- **Actually rendered**: `sddm-greeter --test-mode` under Xvfb at
  1920×1080 loads the theme with no QML errors (see `preview.png`).
  Clock, date, emblem, fields, and Login button all render as designed.
  Two real bugs were found and fixed during that test:
  1. `TextBox`/`PasswordBox` have no `placeholderText` property in
     SDDM's components (they are `FocusScope` wrappers, not `TextField`s)
     — replaced with small field labels and the components' real
     properties (`color` is the *background*, `textColor` is the text).
  2. The greeter on this host cannot decode SVG (`afo-emblem.svg:
     Unsupported image format`) — the emblem is now a rendered PNG.

## Known limits

- **User list / session selector**: shown only when more than one user /
  session exists (`userModel.count > 1`, `sessionModel.count > 1`). In
  `sddm-greeter --test-mode` there is a single dummy user/session, so
  neither rendered in the preview; the code paths use the standard
  `userModel`/`sessionModel` roles (`name`, `realName`, `icon`,
  `lastUser`, `lastIndex`) and are untested with multiple real users.
- **Power buttons**: gated on `sddm.canSuspend` / `canReboot` /
  `canPowerOff`. In test mode the greeter has no daemon connection, so
  these are false and the buttons are hidden; they were verified to
  render (Suspend / Reboot / Shutdown pills, bottom-right) in a temporary
  copy with the gating forced on. They will appear on a real system.
- **No keyboard-layout selector**: SDDM's `ComboBox` default delegate
  expects model items with a `name` role, which the plain string list
  `keyboard.layouts` does not provide — a selector built on it renders
  blank. Deliberately omitted rather than shipped broken.
- **Login itself untested**: test mode has no PAM/daemon backend
  (`Socket error: QLocalSocket::connectToServer`), so `sddm.login()` was
  never exercised end-to-end. First real boot must confirm an actual
  login works.
- The theme targets SDDM 0.20+ / Qt 6 as shipped by Debian 13. It was
  rendered here against Ubuntu's Qt 5-based SDDM 0.20 (same
  `SddmComponents 2.0` API); re-verify the preview on a Debian 13 host
  or in the AFO image before calling it final.
