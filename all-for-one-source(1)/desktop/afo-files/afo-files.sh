#!/bin/sh
# afo-files.sh — launcher for AFO Files (All For One file manager).
# Runs the Qt6 QML runtime binary next to this script, with the AFO.Brand
# import path exposed so `import AFO.Brand 1.0` resolves.
# Usage: afo-files.sh [start-folder]
set -e

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)

# Brand module lives in ../afo-brand; imports/AFO/Brand is a symlink to it.
# Exported as a belt-and-braces measure; main.cpp also adds the path.
if [ -d "$HERE/imports" ]; then
    QML2_IMPORT_PATH="$HERE/imports${QML2_IMPORT_PATH:+:$QML2_IMPORT_PATH}"
    export QML2_IMPORT_PATH
fi

BIN="$HERE/afo-files-bin"
if [ ! -x "$BIN" ]; then
    # Installed layout fallback.
    BIN="/usr/bin/afo-files-bin"
fi
if [ ! -x "$BIN" ]; then
    echo "afo-files: launcher binary not found (looked in $HERE and /usr/bin)." >&2
    echo "Rebuild it: see README.md." >&2
    exit 1
fi

exec "$BIN" "$@"
