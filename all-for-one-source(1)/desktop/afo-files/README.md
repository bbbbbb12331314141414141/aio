# AFO Files

A functional file manager for All For One (Debian 13 Trixie + KDE Plasma 6).
1100×700 QML window on the afo-brand theme, with a real C++ filesystem
backend — every operation touches the real filesystem.

## Files

| File | Purpose |
| --- | --- |
| `Main.qml` | Entire UI: header, sidebar, toolbar, path bar, list/grid views, info panel, status bar, sort dropdown, dialogs |
| `FileModel.h` / `FileModel.cpp` | C++ backend: `QAbstractListModel` listing + all file operations |
| `FileUtils.js` | Pure-QML helpers shared by `Main.qml` and the QML test (size/date formatting, file categories, breadcrumbs) |
| `main.cpp` | Qt6 QML runtime entry point; registers `FileModel`, wires the brand import path |
| `afo-files.pro` | qmake project for the launcher binary |
| `afo-files-bin` | Built launcher binary (Qt 6.4.2, Debian Qt packages only) |
| `afo-files.sh` | Launcher script |
| `afo-files.desktop` | Desktop entry (Exec resolves relative to the desktop file via `%k`) |
| `assets/icon-*.svg` | Original sidebar icons (Pictures, Music, Video, Devices) in brand style; brand icons come from `afo-brand` |
| `imports/AFO/Brand` | Symlink → `../../afo-brand`, so `import AFO.Brand 1.0` resolves |
| `imports/AFO/assets` | Symlink → `../../afo-brand/assets` (keeps the brand components' relative `../assets/…` references working) |
| `tests/` | `tst_afofiles.qml` (qmltestrunner suite), `test_main.cpp` + `test.pro` (CLI filesystem harness), `filesystem-exercise.sh` |

## Architecture — why C++ instead of FolderListModel

`Qt.labs.folderlistmodel` was considered first, but this system only ships
the `libQt6LabsFolderListModel.so` *library* — there is no QML plugin
directory for it, so `import Qt.labs.folderlistmodel` fails at runtime.
Pure QML/JS has no filesystem access either, and no PyQt6/PySide6 is
installed. The approach that actually works with the installed Qt 6.4.2
is a small C++ backend compiled with the already-installed
`qt6-base-dev` + `qt6-declarative-dev`:

- `FileModel : QAbstractListModel` — roles `name`, `path`, `isDir`, `size`,
  `modified`, `modifiedText`, `sizeText`, `type`. Lists with `QDir`,
  sorts in C++ (name/size/date, asc/desc, directories first), filters
  case-insensitively within the current folder, hides dotfiles.
- `main.cpp` — `QGuiApplication` + `QQmlApplicationEngine`, registers
  `FileModel` as `AFO.Files 1.0`, adds `<appdir>/imports` to the import
  path, exposes `brandAssets` (absolute file URL of the brand assets)
  as a context property, loads `Main.qml` next to the binary
  (fallback `/usr/share/afo-files/Main.qml`).
- There is no `qml`/`qmlscene` binary in Debian's Qt 6.4.2 packages, so
  the compiled binary *is* the real Qt6 QML runtime path.

## How each operation is implemented

| Operation | Implementation |
| --- | --- |
| Navigate (double-click folder, sidebar places, breadcrumb, editable path, `afo-files.sh <dir>`) | `FileModel::navigate()` + history stacks; `goBack()` / `goForward()` / `goUp()` / `goHome()` |
| List / grid view | One model, `ListView` and `GridView` toggled by the toolbar button |
| Sort name/size/date asc/desc | C++ comparator in `reload()`; sort dropdown + clickable column headers |
| Search / filter in current folder | `filter` property, substring match on names, case-insensitive |
| File details | Info panel reads the selected *path* (single source of truth): row and details are re-derived via `indexOfPath()` after every reload, so creating/sorting/filtering can never leave the highlight on one item and Details on another. A stale row index + snapshot pair caused exactly that bug (Pictures selected, folder created, highlight moved to Music while Details still said Pictures) — fixed 2026-12-10. Arrow keys (Up/Down, full row in grid view) move the selection with Details in sync. |
| Application detection | `associatedApp()` / `openWithCandidates()` resolve from the real system: `mimeapps.list` default first, else installed `.desktop` files found via `QStandardPaths` (user-local before system), matched on the file's MIME type (+ parents). No hardcoded app list. Details shows "Opens with: <app>" or honestly "No associated application". `openEntry()` uses the default app via `QDesktopServices`; `openWith()` launches a chosen handler from its real `Exec` line (terminal apps need a terminal emulator, else it reports so). `.desktop` / `mimeapps.list` files are parsed line by line (`readIniGroup`): `QSettings`' INI backend truncates values at `;`, which kept only the first MIME type of each app (Vim/ImageMagick were missed). |
| Right-click menu | Right-click selects the item first, then opens a context menu on that same item: Open, Open With (submenu of real detected handlers), Rename, Copy, Cut, Paste (only with a non-empty clipboard), Move to Trash, Delete Permanently, Properties (read-only dialog: name, type, size, modified, location, opens-with). The submenu is rebuilt imperatively (`rebuildOpenWithMenu`) just before the menu pops — an `Instantiator` inside the `Menu` left the submenu empty on Qt 6.4, so it never opened; a declarative "No associated application" row with `visible: false` also still occupied a submenu row, so the empty state is created imperatively too. Live-verified: hovering Open With opens the submenu listing the real handler, and choosing it launches that app. |
| Create folder | Dialog → `createFolder()` (`QDir::mkdir`, rejects duplicates and `/` in names) |
| Rename | Dialog → `renameEntry()` (`QFile::rename`, rejects collisions) |
| Delete to Trash | `trashEntry()` — freedesktop Trash: move to `~/.local/share/Trash/files` + write `.trashinfo` (original path + deletion date); copy+delete fallback across filesystems |
| Delete permanently | Confirm dialog → `deleteEntry()` (`QDir::removeRecursively` / `QFile::remove`) |
| Copy / paste, Cut / paste | Clipboard list + cut flag; `pasteEntries()` copies recursively or moves (`QFile::rename`, else copy+delete); name collisions get ` (copy N)` before the extension |
| Open file | `openEntry()` — folders navigate; files via `QDesktopServices::openUrl()` (default app) |
| Shortcuts | Delete (trash), F2 (rename), Backspace (up), Ctrl+C/X/V, Ctrl+L (edit path) — disabled while typing in a text field |

UI uses only afo-brand components/theme (`AFOHeader`, `AFOButton`,
`AFOSearchField`, `AFOSidebarItem`, `AFOSectionTitle`, `AFOChip` palette
via `AFOTheme`) plus plain theme-coloured layout rectangles. Original art
only — no MHA characters, names, or catchphrases.

## How to run

```sh
# From this directory (binary is prebuilt and shipped here):
./afo-files.sh                 # opens $HOME
./afo-files.sh /tmp/some/dir   # opens a specific folder

# Via the desktop entry (installs with the rest of the desktop):
#   afo-files.desktop  (Exec resolves the launcher next to itself)
```

## How to rebuild the binary

```sh
rm -rf /tmp/afo-files-build && mkdir -p /tmp/afo-files-build
cd /tmp/afo-files-build
qmake6 ~/workspace/all-for-one/desktop/afo-files/afo-files.pro
make
cp afo-files-bin ~/workspace/all-for-one/desktop/afo-files/
```

Requires Debian packages `qt6-base-dev` and `qt6-declarative-dev`
(Qt 6.4.2). The installed AFO image is expected to ship the prebuilt
`afo-files-bin` + `Main.qml` + `imports/` together; the `.desktop`
`Exec`/`Icon` paths are rewritten at packaging time.

## Verification (2026-12-10, Qt 6.4.2, this machine)

- **qmllint** (`/usr/lib/qt6/bin/qmllint -I imports Main.qml`):
  remaining warnings are qmllint 6.4.2 type-DB gaps only — `FileModel`
  members (C++-registered type, no `.qmltypes` shipped), the
  `brandAssets` context property, `model.*` roles in delegates, and
  `Image.sourceSize` (the brand's own files warn identically).
  No syntax or binding errors. Runtime is authoritative.
- **QML tests**: `xvfb-run -a qmltestrunner -input tests/tst_afofiles.qml`
  → **6 passed, 0 failed** (formatSize, formatDate, category,
  breadcrumbParts).
- **Filesystem exercise**: `tests/filesystem-exercise.sh` builds and runs
  `tests/test_main.cpp` against a fresh temp dir →
  **62 checks, 0 failures**. It asserts on disk after each step:
  create folder, seed files, sort name/size/date, filter (incl.
  case-insensitive and no-match), rename (+ collision rejection),
  copy/paste (unique ` (copy N)` name), cut/paste move into a subfolder,
  back/forward/up history, open-dir navigation, trash (file lands in
  `~/.local/share/Trash/files` with `.trashinfo`), permanent delete.
  The trashed test file is removed from Trash again by the harness.
- **Live UI run**: `./afo-files.sh /tmp/afo-files-demo` under Xvfb —
  zero QML errors/warnings in the log. Rendered screenshot viewed at
  `/tmp/afo-files-preview.png`: sidebar, breadcrumb, toolbar, list with
  sizes/dates/types, Details panel, status bar all render in brand
  colours. Clicked a row with xdotool (selection + Details panel
  verified), opened the New Folder dialog, typed `FromUI`, pressed
  Enter — the folder appeared in the list, status read
  `Created folder "FromUI".`, and `ls` confirmed it on disk.
- **Forbidden strings**: a case-insensitive grep for the forbidden MHA
  names/catchphrases from the task brief over `desktop/afo-files/` and
  `desktop/afo-brand/` → clean.

## Limits

- Hidden (dot) files are not shown; there is no toggle yet.
- Single selection only; no multi-select, drag-and-drop, or thumbnails.
- Trash is move-only: no Trash folder view or restore UI yet.
- No progress reporting for very large copy/move operations.
- `openEntry()` relies on the desktop's default-application associations
  (`QDesktopServices::openUrl`); headless/unknown types report
  "No application can open …" in the status bar.
- `desktop-file-validate` is not installed on this machine, so the
  `.desktop` file was not validator-checked (syntax follows the
  freedesktop spec; `Icon=afo-emblem` assumes the emblem is installed
  as an icon-theme icon at packaging time).
- The shipped `afo-files-bin` is built for this host (amd64, Qt 6.4.2);
  the ARM64 image build must rebuild it from `afo-files.pro` for its
  own architecture.
