# AFO Welcome Center

First-run welcome window for All For One: hero banner, quick actions,
feature cards, on-demand system information, and a "Don't show again"
preference. It is the first thing a new user sees after logging in, and
the place that points them at installing, exploring, and learning the
system.

## What it is

- `Main.qml` — the whole UI (1100×700 window). Uses **only** afo-brand
  components and the `AFOTheme` singleton (`import AFO.Brand 1.0`):
  `AFOHeader`, `AFOButton`, `AFOCard`, `AFOChip`, `AFOSectionTitle`, plus
  the brand emblem, wordmark, and icons. No other styling is introduced.
- `launcher/main.cpp` + `launcher/CMakeLists.txt` — a tiny Qt6 QML
  launcher (`afo-welcome` binary). Qt 6 ships no `qmlscene`/`qml`
  runtime binary, so this minimal `QGuiApplication` +
  `QQmlApplicationEngine` program is the real runtime. It also exposes
  the `AfoBridge` object to QML: the only way QML can start programs,
  run `afo-info`, read files, resolve brand assets, and persist the
  "Don't show again" setting (QML has no `QProcess` or `QSettings`).
- `afo-welcome.sh` — development launcher: builds a temporary QML
  import tree exposing afo-brand as `AFO/Brand`, then runs the launcher
  binary against `Main.qml`.
- `afo-welcome.desktop` — desktop entry (`Categories=Utility`,
  `Exec=/usr/lib/afo/afo-welcome`).
- `etc/xdg/autostart/afo-welcome.desktop` — autostart copy, run with
  `--autostart` so it exits quietly when "Don't show again" is set.

## Quick actions (what each button really does)

| Button | Behaviour |
|---|---|
| Explore the desktop | Closes the window (`Qt.quit()`). Always works. |
| Install All For One | Starts `calamares` via `QProcess` when it exists. When Calamares is not installed (e.g. this dev VM), shows an honest on-screen note instead of failing. |
| System info | Runs `system/afo-info/afo-info.py --json` via `QProcess`, parses the JSON, and shows name, version, architecture, kernel, and package-maintenance note in a card. If `afo-info.py` is missing, shows the error. |
| Settings | Opens the first Plasma settings app found: `systemsettings`, then `systemsettings5`, then `kcmshell6`. Shows a note if none is found. |
| Help | Renders `desktop/README.md` as text in an in-app dialog (repo layout first, then `/usr/share/doc/all-for-one/README.md` / `/usr/share/afo/README.md` when installed). |

Without the launcher (e.g. under `qmltestrunner`, where `AfoBridge` is
absent) every action degrades to an on-screen note explaining that the
launcher is required — nothing pretends to work.

## "Don't show again"

Persisted by the launcher with `QSettings` (INI format) to
`~/.config/afo-welcome/settings.ini` (`dontShowAgain=true`). The
autostart entry runs the binary with `--autostart`, and the binary
exits quietly before creating a window when the setting is set. A
manual launch always shows the window.

## How to run

From a checkout (development):

```sh
cmake -S launcher -B launcher-build -DCMAKE_BUILD_TYPE=Release
cmake --build launcher-build
./afo-welcome.sh
```

`afo-welcome.sh` finds the launcher binary in this order:
`$AFO_WELCOME_LAUNCHER`, `/usr/lib/afo/afo-welcome`,
`launcher-build/afo-welcome` next to the script.

On the installed image:

```sh
/usr/lib/afo/afo-welcome            # shows the window
/usr/lib/afo/afo-welcome --autostart   # autostart: exits if opted out
```

## Installed layout (for the image build / coordinator)

- Binary: `/usr/lib/afo/afo-welcome` (CMake `install(TARGETS …
  RUNTIME DESTINATION lib/afo)`)
- QML: `/usr/share/afo/afo-welcome/Main.qml`
- Brand module: `/usr/lib/afo/qml/AFO/Brand` (the launcher adds
  `/usr/lib/afo/qml` to its import paths; the module dir must contain
  `qmldir`, `AFOTheme.qml`, `components/`, and `assets/`)
- Desktop entry: `/usr/share/applications/afo-welcome.desktop`
- Autostart: `/etc/xdg/autostart/afo-welcome.desktop`

The launcher resolves `afo-info.py` and the help document from the
repo layout (`../../system/afo-info/afo-info.py`,
`../README.md`) as well as the installed layout
(`/usr/lib/afo/afo-info/afo-info.py`, `/usr/share/doc/all-for-one/README.md`).

## Wiring note (for the coordinator)

The stock `plasma-welcome` autostart should be disabled in favour of
this app in the next image build — this directory only ships the AFO
autostart entry; it does not touch any Plasma default. Nothing in this
app forks, patches, rebuilds, replaces, or shadows a Debian package:
the only compiled piece is the AFO-original launcher, built against
Debian-maintained Qt6 (`qt6-base-dev`, `qt6-declarative-dev`).

## Verification (done on the dev VM, 2026-12-10)

- `qmllint` on `Main.qml`: warnings only, all in the known
  `qmllint` 6.4.2 type-DB gaps (`Image.sourceSize`,
  `Layout.alignment`, `MouseArea.cursorShape` in brand files) plus an
  "unqualified access" note for the `AfoBridge` context property and a
  deferred-`contentItem` note on the help `Dialog`. No errors.
- `qmltestrunner` under `xvfb-run`: 10/10 pass — window size, all five
  quick-action buttons present, four feature cards, guarded actions
  show honest notes without a bridge, "Don't show again" toggles.
- Real runtime: the compiled launcher renders the app under Xvfb
  (`--screenshot` hook); the screenshot was viewed and the layout,
  hero, buttons, and cards all render. System-info card and help
  dialog were rendered and viewed the same way.
- `afo-info --json` runs through the bridge and parses (name, version,
  architecture, kernel, package-maintenance note).
- `~/.config/afo-welcome/settings.ini` is written on toggle, and
  `--autostart` exits silently with the setting on.
- Forbidden strings (the MHA character names and catchphrases listed in
  the task brief): grep-clean. All brand SVGs parse as XML.

## Limits

- Calamares and Plasma System Settings are not installed on the dev
  VM, so Install/Settings were verified only as far as their guarded
  "not found" notes; the launch paths themselves are the same
  `QProcess::startDetached` call used for the verified paths and need
  a live-image run to see them open.
- On this dev VM `afo-info` reports the host OS (Ubuntu 24.04) from
  `/etc/os-release`; on the AFO image it reads `/etc/afo-release`
  first, as designed.
- The app has not been run on a real Plasma session or on ARM64 — only
  under Xvfb on this x86_64 dev VM.
- The help dialog renders `desktop/README.md` as plain text; it is a
  document viewer, not a browser.
