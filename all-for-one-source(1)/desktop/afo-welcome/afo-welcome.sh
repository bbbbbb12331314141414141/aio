#!/bin/sh
# afo-welcome.sh — Run the AFO Welcome Center from the source tree.
#
# Sets up a QML import path that exposes the afo-brand module as
# AFO/Brand (import AFO.Brand 1.0 only resolves when the module dir is
# exposed as <importpath>/AFO/Brand), then runs the tiny Qt6 launcher
# (launcher/main.cpp) against Main.qml.
#
# The installed image does not use this script: afo-welcome.desktop
# Execs /usr/lib/afo/afo-welcome directly, and that binary finds
# Main.qml at /usr/share/afo/afo-welcome/Main.qml and the brand module
# at /usr/lib/afo/qml/AFO/Brand. This script exists for development and
# for running from a checkout.
#
# Launcher lookup order:
#   1. $AFO_WELCOME_LAUNCHER (if set)
#   2. /usr/lib/afo/afo-welcome (installed)
#   3. launcher-build/afo-welcome next to this script (cmake build dir)
#
# Build the launcher with:
#   cmake -S launcher -B launcher-build -DCMAKE_BUILD_TYPE=Release
#   cmake --build launcher-build
#
# Usage: ./afo-welcome.sh [--autostart] [--screenshot <path>]

set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
APP_DIR="$SCRIPT_DIR"

# --- Locate the launcher binary -------------------------------------------
if [ -n "${AFO_WELCOME_LAUNCHER:-}" ]; then
    LAUNCHER="$AFO_WELCOME_LAUNCHER"
elif [ -x /usr/lib/afo/afo-welcome ]; then
    LAUNCHER=/usr/lib/afo/afo-welcome
elif [ -x "$APP_DIR/launcher-build/afo-welcome" ]; then
    LAUNCHER="$APP_DIR/launcher-build/afo-welcome"
else
    echo "afo-welcome: no launcher binary found." >&2
    echo "Build it with:" >&2
    echo "  cmake -S \"$APP_DIR/launcher\" -B \"$APP_DIR/launcher-build\" -DCMAKE_BUILD_TYPE=Release" >&2
    echo "  cmake --build \"$APP_DIR/launcher-build\"" >&2
    echo "or set AFO_WELCOME_LAUNCHER to a built afo-welcome binary." >&2
    exit 1
fi

# --- Expose AFO.Brand on a QML import path --------------------------------
# The module dir must appear as <importpath>/AFO/Brand.
if [ -d /usr/lib/afo/qml/AFO/Brand ]; then
    # Installed brand module; the launcher also adds this path itself.
    export QML2_IMPORT_PATH="/usr/lib/afo/qml${QML2_IMPORT_PATH:+:$QML2_IMPORT_PATH}"
elif [ -d "$APP_DIR/../afo-brand" ]; then
    IMPORT_ROOT=$(mktemp -d /tmp/afo-qml-imports.XXXXXX)
    trap 'rm -rf "$IMPORT_ROOT"' EXIT INT TERM
    mkdir -p "$IMPORT_ROOT/AFO"
    ln -s "$APP_DIR/../afo-brand" "$IMPORT_ROOT/AFO/Brand"
    export QML2_IMPORT_PATH="$IMPORT_ROOT${QML2_IMPORT_PATH:+:$QML2_IMPORT_PATH}"
else
    echo "afo-welcome: afo-brand module not found (looked for $APP_DIR/../afo-brand and /usr/lib/afo/qml/AFO/Brand)." >&2
    exit 1
fi

exec "$LAUNCHER" "$APP_DIR/Main.qml" "$@"
