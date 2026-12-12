#!/bin/bash
# afo-settings.sh — build (if needed) and launch AFO Settings.
#
# Qt 6 has no qmlscene; the real runtime is the small C++ host built from
# main.cpp / AfoBackend.cpp (see CMakeLists.txt), which loads Main.qml.
# The binary is built into desktop/afo-settings/.build/ on first run (or
# whenever the sources are newer than the binary). It needs cmake + a Qt 6
# development install (qt6-base-dev, qt6-declarative-dev on Debian).
#
# Usage:
#   ./afo-settings.sh [--panel <name>] [--screenshot <png>]
# Panels: appearance, wallpaper, network, sound, about.
# --screenshot renders the window, saves a PNG, and quits (verification).
# AFO_SETTINGS_AUTOTEST=1 runs the config round-trip + About self-test
# and quits (verification).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="$SCRIPT_DIR/.build"
BIN="$BUILD_DIR/afo-settings"

if ! command -v cmake >/dev/null 2>&1; then
    echo "afo-settings: cmake is required to build the launcher (not found in PATH)" >&2
    exit 1
fi

needs_build=0
if [ ! -x "$BIN" ]; then
    needs_build=1
elif [ "$SCRIPT_DIR/main.cpp" -nt "$BIN" ] \
  || [ "$SCRIPT_DIR/AfoBackend.cpp" -nt "$BIN" ] \
  || [ "$SCRIPT_DIR/AfoBackend.h" -nt "$BIN" ] \
  || [ "$SCRIPT_DIR/CMakeLists.txt" -nt "$BIN" ]; then
    needs_build=1
fi

if [ "$needs_build" = 1 ]; then
    echo "afo-settings: building launcher in $BUILD_DIR ..." >&2
    cmake -S "$SCRIPT_DIR" -B "$BUILD_DIR" -DCMAKE_BUILD_TYPE=Release >/dev/null
    cmake --build "$BUILD_DIR" -j"$(nproc 2>/dev/null || echo 2)"
fi

exec "$BIN" "$@"
