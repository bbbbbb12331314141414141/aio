# AFO Store

An original All For One app for browsing and installing software. It is
not a Discover fork: it is a small QML front end over a curated catalogue
(`apps.json`) and a small C++ backend (`src/StoreBackend.cpp`) that asks
the real system — `dpkg-query` for Debian packages, `flatpak info` for
Flatpaks, `snap list` for Snaps — whether something is installed, and
performs installs through `pkexec apt` / `flatpak` / `pkexec snap` while
reporting the real command, exit code and output.

## Files

| File | What it is |
| --- | --- |
| `Main.qml` | The whole UI (1100×700): header + search, category sidebar, app grid, detail panel, status bar. Uses only `afo-brand` components and `AFOTheme`. |
| `apps.json` | The catalogue: 53 apps (name, package, category, description, icon key, source: Debian, Flatpak or Snap). |
| `src/main.cpp` | Tiny Qt 6 host: `QGuiApplication` + `QQmlApplicationEngine`, exposes the backend as `storeBackend`. Qt 6 ships no `qmlscene`, so this is the runtime. |
| `src/StoreBackend.h` / `.cpp` | Install-state checks and install/remove actions via `QProcess`. No shell is involved; package names, Flatpak IDs and snap names are validated before use. |
| `afo-store.sh` | Launcher: builds the host on first run (or when sources change), sets up the `AFO/Brand` import path, runs the app. |
| `afo-store.desktop` | Desktop entry (see Packaging below). |
| `tst_store.qml` | Headless runtime tests (qmltestrunner). |
| `tests/test_backend.cpp` + `tests/fakebin.h` + `tests/run.sh` | QtTest harness for the backend's Flatpak/Snap paths, using fake `flatpak`/`snap`/`pkexec` commands on PATH (see Tests). `tests/live_driver.cpp` is a one-shot driver that exercised the real backend against real flatpak/snapd during development; it is not part of the shipped store. |
| `.build/` | Build output of the launcher host (generated, not source). |

## Data source — what is in the catalogue, and how it was checked

Every Debian entry names a real binary package in Debian 13 (trixie),
checked 2026-12-10 against the `packages.debian.org` trixie package list
and the Debian wiki. Every Flatpak entry names a real Flathub
application ID, checked against Flathub project pages. Every Snap entry
names a real snap in the Snap Store, checked 2026-12-11 against
`snapcraft.io`.

Two corrections came out of that check, and the catalogue reflects them:

- **OBS Studio is a Flatpak here** (`com.obsproject.Studio`): Debian 13
  does not ship an `obs-studio` binary package (it was marked for
  autoremoval from testing in September 2025 and is absent from the
  trixie package list).
- **Luanti, not Minetest**: the voxel engine was renamed upstream and in
  Debian; trixie ships `luanti` (the Debian wiki's Games/Luanti page
  lists it as available as of Trixie).
- **Steam is `steam-installer` from contrib** (Debian wiki, Steam page),
  and it is amd64-only: Debian ships no native Steam client for arm64.
  The detail panel says so on the Steam entry.
- **2026-12-11 additions** (verified the same day): **Ark** (`ark`,
  packages.debian.org trixie, 4:25.04.3-1 — KDE's archive manager);
  **ReText** (`retext`, packages.debian.org trixie, 8.1.0-2 — Markdown
  and reStructuredText editor with live preview); **Visual Studio Code**
  (`com.visualstudio.code`, Flathub — the proprietary Microsoft build,
  a community repackaging not supported by Microsoft; VSCodium stays
  listed alongside it as the telemetry-free community build).
- **Already in the catalogue, not added twice:** VLC is already the
  media/audio player entry (`vlc`, Debian main) — there was no separate
  generic media or audio player to replace; Spectacle is already the
  screenshot app; LibreOffice and Okular (the PDF reader) are already
  listed. No archive tool existed before, so Ark was added rather than
  replacing anything.
- **2026-12-11 expansion** (14 apps, all verified the same day against
  `packages.debian.org` trixie or Flathub): Coding/Development — Geany
  (`geany`), Meld (`meld`), Git Cola (`git-cola`), KDevelop
  (`kdevelop`); Gaming — Battle for Wesnoth (`wesnoth`), OpenTTD
  (`openttd`), SuperTux (`supertux`), Heroic Games Launcher
  (`com.heroicgameslauncher.hgl`, Flathub); Office — GnuCash
  (`gnucash`), KOrganizer (`korganizer`), Xournal++ (`xournalpp`);
  Education (new category, sidebar icon `icon-info`) — GCompris
  (`gcompris-qt`), KStars (`kstars`), Kalzium (`kalzium`). Two checked
  candidates were left out because they are not in trixie: OpenMW
  (`openmw`, "Package not available in this suite") and Anki (`anki`,
  same). The Education category was also added to the sidebar list in
  `Main.qml`, which is hardcoded separately from `apps.json`.
- **2026-12-11 Snap entries** (5 apps, all verified the same day against
  the Snap Store at `snapcraft.io`): Chromium (`chromium`, Internet —
  the open-source browser project, Snap published by Canonical), Slack
  (`slack`, Internet — team messaging; Slack labels the Linux build
  beta), Telegram (`telegram-desktop`, Internet), Postman (`postman`,
  Development — API platform), Zoom (`zoom-client`, Office — an
  unofficial repack of Zoom's Debian package by the Snap publisher,
  which the detail panel says). No new category was needed. Snap apps
  are labelled "Snap" with the `stable` channel shown, distinct from
  Debian and Flatpak entries. **snapd is not in the AFO package
  manifests yet** (checked 2026-12-11: `flatpak` is in
  `build/common/packages/services.list.chroot` and in the AMD64 image
  manifest, `snapd` is in neither) — adding `snapd` to the manifests is
  a documented wiring step for the next image build (see Limits), and
  the store says so in the UI when snapd is missing instead of failing
  silently.

The remaining Debian names (Firefox ESR, Thunderbird, VLC, GIMP,
Inkscape, LibreOffice, Kate, Konsole, Okular, Kdenlive, Audacity,
Blender, Krita, digiKam, Kodi, Scribus, Calibre, FreeCAD, qBittorrent,
FileZilla, KeePassXC, Spectacle, Stellarium, 0 A.D., SuperTuxKart) are
long-standing Debian main packages; spot checks against the trixie list
confirmed `0ad`, `firefox-esr`, `gimp` and `kate` directly, and a trixie
live-image package list confirmed the KDE/media set. If a name ever stops
existing in trixie, the store still behaves honestly: `dpkg-query`
reports it not-installed and an install attempt fails with apt's real
error shown in the detail panel.

## How install state is checked

On load, the backend runs one read-only query per app:

- Debian: `dpkg-query -W -f='${Status}\t${Version}' <package>` —
  installed only when the status is exactly `install ok installed`.
  The version shown in the detail panel comes from the same query.
- Flatpak: `flatpak info <application-id>` — installed only when it
  exits 0. If `flatpak` is not on the system, Flatpak entries report
  "State unknown" instead of guessing. The version shown comes from
  the `Version:` line (indented in real `flatpak info` output); runtimes
  have no version line, so they show no version.
- Snap: `snap list <name>` — installed only when it exits 0, with the
  version taken from the second output column. If `snap` is not on the
  system, Snap entries report "State unknown". If snapd is installed
  but not running, the state is "unknown" with that reason (a bare
  non-zero exit is not misread as "not installed").

"Installed" is never shown unless the query above confirms it.

The sidebar also shows live source health from the backend
(`checkFlathub` / `checkSnapd`): whether the Flathub remote is
configured, and whether snapd is present and responding.

## How install / remove really behaves

Clicking Install/Remove in the detail panel calls
`StoreBackend.startAction()`, which runs the command asynchronously
(a `QProcess` owned by the backend) so the window keeps repainting
during the download. While a task runs the detail panel shows a
progress bar — determinate when the command's own output reports a
percentage (flatpak/apt/snap all print them), an animated
indeterminate bar until then — labelled with the app name, the
Install button disables and reads "Installing…", and the app's tile
and detail chip read "Installing…". On completion the backend
re-queries the real state and the UI shows "Installed" (or the
error, with the command's last error line) and a status message
such as "Spotify installed.". This is the fix for Adrian's
2027-01-01 live test: Spotify did install, but the old synchronous
call froze the window for the whole download with no progress and
no installed update, so it looked like a crash. The synchronous
`runAction()` remains for tests and as a fallback if new QML lands
on an older backend binary via the branding updater.

- Debian: runs `pkexec apt install -y <package>` (or `apt remove -y`).
  `pkexec` pops the system authentication dialog. If `pkexec` is not
  installed, nothing is attempted: the button shows the exact command
  to run in a terminal instead.
- Flatpak: runs `flatpak install --system -y --noninteractive
  flathub <id>` (or `flatpak uninstall --system -y
  --noninteractive <id>`) directly. System-wide matches the image,
  whose permissions hook registers the `flathub` remote with
  `flatpak remote-add --system` from the shipped
  `/etc/flatpak/remotes.d/flathub.flatpakrepo`; the backend checks
  `flatpak remote-list --system` before installing, and flatpak's
  system helper asks for administrator approval through polkit
  when the policy requires it. `--noninteractive` plus stdin from
  `/dev/null` means no prompt can hang the install. If `flatpak`
  is missing, the exact
  command is shown instead. **Installs refuse up front when the
  Flathub remote is missing**, with the exact fix, instead of letting
  `flatpak install` fail cryptically. The detail panel offers an **Add
  Flathub** button for a Flatpak app when the remote is missing; it runs
  `pkexec flatpak remote-add --system --if-not-exists flathub
  https://dl.flathub.org/repo/flathub.flatpakrepo` (user-approved) and
  only reports success when re-reading `flatpak remote-list --system`
  confirms
  the remote. Removals do not need the remote.
- Snap: runs `pkexec snap install <name>` (or `pkexec snap remove
  <name>`). `pkexec` pops the system authentication dialog. If snapd
  is missing or not running, the action refuses up front with the exact
  fix. The detail panel offers an **Install snapd** button for a Snap
  app when snapd is not installed; it installs the `snapd` Debian
  package through the Debian path above. (Snap apps in the catalogue
  are all strictly confined, so no `--classic` flag is needed.)

After the command finishes, the backend **re-queries the real install
state** and only then updates the UI. The detail panel shows the exact
command run, its exit code, and the tail of its stdout/stderr. An action
counts as done only when the command exited 0 *and* the re-query
confirms the requested end state.

## Run it

```sh
./afo-store.sh
```

Build requirements (Debian packages): `g++`, `pkg-config`,
`qt6-base-dev`, `qt6-declarative-dev`. The script builds the launcher
host into `.build/` on first run. `afo-brand` must sit next to this
directory (`../afo-brand`); the script exposes it as `AFO/Brand` on the
QML import path via a temporary symlink tree.

## Tests

```sh
IMPORT_DIR=$(mktemp -d); mkdir -p "$IMPORT_DIR/AFO"
ln -sfn "$PWD/../afo-brand" "$IMPORT_DIR/AFO/Brand"
QML_XHR_ALLOW_FILE_READ=1 QML_IMPORT_PATH="$IMPORT_DIR" \
  xvfb-run -a /usr/lib/qt6/bin/qmltestrunner -input tst_store.qml
```

The tests use a stub backend (only `vlc` reports installed) and cover
catalogue load, per-source counts (42 Debian, 6 Flatpak, 5 Snap),
category filtering, search filtering, combined filtering, installed-state
display, the detail view, the honest install-error path, the Flathub
warning + Add Flathub button, the snapd warning + Install snapd button,
and the exact Snap install command. `qmllint` can be run the same way:

```sh
/usr/lib/qt6/bin/qmllint -I "$IMPORT_DIR" Main.qml tst_store.qml
```

Note: `qmllint` 6.4.2 has gaps in its type database for QtQuick Controls
types; the runtime test above is authoritative.

The C++ backend's Flatpak/Snap paths have their own harness, which runs
the real `StoreBackend` against fake `flatpak`/`snap`/`pkexec` commands
first on PATH (state files in a fresh temp dir per test, so nothing on
the real system is installed or removed):

```sh
cd tests && ./run.sh
```

It covers: Flathub not-configured detection, the Flatpak install
pre-check refusal, `addFlathub` (including idempotency), a full Flatpak
install/remove cycle with state re-query, `checkSnapd` ready/missing/
not-responding, a full Snap install/remove cycle with state re-query,
invalid names, and read-only Debian `dpkg-query` checks.

Live verification done during development (2026-12-11, Ubuntu 24.04
host): Flathub remote added live; KCalc (`org.kde.kcalc`) installed live
twice from Flathub and uninstalled live through the real backend (exit 0,
re-query confirmed), with its version (`26.08.3`) parsed from real
`flatpak info` output; snapd 2.78 started under systemd and `snap
version` / `snap list` answered live through the real backend. A live
Snap *install* could not complete on this host: snapd runs, but the
system does not support mounting squashfs images
(`cannot mount squashfs image ... mount failed`), so `snap install
hello-world` fails at snapd's system check. The Snap install/remove
command construction and state re-query are therefore covered by the
fake-command harness above, not by a live install; re-test the live
install on a machine whose kernel/container allows squashfs mounts.

## Limits and next steps (install wiring)

1. **Status checks are still synchronous.** Install/remove now run
   asynchronously with progress (see above), but `checkStatus`
   still blocks the UI thread briefly per app during the catalogue
   refresh at startup (one `dpkg-query`/`flatpak info`/`snap list`
   each). After an install only the acted-on app's state is
   updated, from the backend's re-query.
2. **No `apt update` before install.** The store runs `apt install`
   directly; if the apt cache is stale the install fails with apt's
   real error. A follow-up could offer a `pkexec apt update` step.
3. **Flatpak needs the Flathub remote.** The store now handles this
   explicitly (see above): a missing remote is reported in the sidebar
   and the detail panel, with an Add Flathub button. The OS image
   should still add the remote at install time so the first run is
   already ready.
4. **Snap needs snapd in the image, and a running snapd service.**
   `snapd` is not in the AFO package manifests yet; add it to the
   manifests for the next image build, and make sure the snapd service
   is enabled so `snap version` responds. The store reports "snapd not
   installed" / "snapd not running" honestly when either is true, and
   offers to install the `snapd` package. A live Snap install also
   needs squashfs mount support on the target machine (see Tests).
4. **No app icons yet.** Tiles show the app's initial letter on an
   AFO tile. Real per-app icons (from the Debian package or Flathub)
   are a follow-up; the `icon` field in `apps.json` currently selects
   the brand icon used for the app's category.
5. **Packaging.** In the OS image the compiled host is
   `/usr/lib/afo/afo-store`, `Main.qml`/`apps.json` are under
   `/usr/share/afo/afo-store/`, the desktop entry execs the host
   directly, and `/usr/local/bin/afo-store` is a thin PATH wrapper
   exec'ing the host (same pattern for afo-settings, afo-files,
   afo-welcome; afo-security delegates to its `/usr/bin` launcher).
   The repo-layout `afo-store.desktop`/`afo-store.sh` pair is for
   running from a checkout.
6. **No welcome-app precedent in-tree.** No welcome app exists in this
   repository to copy a runtime approach from, so the launcher host
   above is the approach: a minimal compiled Qt 6 QML host, built from
   Debian packages only.
