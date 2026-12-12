#!/bin/sh
# afo-security.sh — launch AFO Shield (the AFO Security app).
#
# Runtime approach: Qt 6 ships no qmlscene, so the app runs in a tiny
# compiled Qt 6 host (src/main.cpp + src/SecurityBackend.cpp) that loads
# Main.qml and exposes the security backend. The host is built on first
# run (and rebuilt when its sources change) from Debian packages only:
# g++, pkg-config, qt6-base-dev, qt6-declarative-dev.
#
# The AFO.Brand QML module lives in ../afo-brand. `import AFO.Brand 1.0`
# only resolves when that directory is exposed as AFO/Brand on an import
# path, so this script builds a small import tree in a temp dir and
# points QML_IMPORT_PATH at it. Nothing is copied: the tree is a symlink.
set -eu

SECURITY_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
BRAND_DIR="$SECURITY_DIR/../afo-brand"
BIN="$SECURITY_DIR/.build/afo-security"

if [ ! -d "$BRAND_DIR" ]; then
    echo "afo-security: brand directory not found: $BRAND_DIR" >&2
    exit 1
fi

IMPORT_DIR=$(mktemp -d /tmp/afo-security-imports.XXXXXX)
trap 'rm -rf "$IMPORT_DIR"' EXIT INT TERM
mkdir -p "$IMPORT_DIR/AFO"
ln -sfn "$BRAND_DIR" "$IMPORT_DIR/AFO/Brand"

export QML_IMPORT_PATH="$IMPORT_DIR${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
export QML_XHR_ALLOW_FILE_READ=1

# (Re)build the launcher host when it is missing or its sources are newer.
NEED_BUILD=0
if [ ! -x "$BIN" ]; then
    NEED_BUILD=1
else
    for src in "$SECURITY_DIR"/src/main.cpp "$SECURITY_DIR"/src/SecurityBackend.cpp "$SECURITY_DIR"/src/SecurityBackend.h; do
        if [ "$src" -nt "$BIN" ]; then
            NEED_BUILD=1
        fi
    done
fi
if [ "$NEED_BUILD" = 1 ]; then
    echo "afo-security: building launcher host…" >&2
    mkdir -p "$SECURITY_DIR/.build"
    if ! command -v pkg-config >/dev/null 2>&1; then
        echo "afo-security: pkg-config is required to build the launcher host" >&2
        exit 1
    fi
    # SecurityBackend uses Q_OBJECT, so its meta-object code must be
    # generated with moc (Qt's Meta-Object Compiler) and linked in.
    MOC=""
    for candidate in /usr/lib/qt6/libexec/moc /usr/lib/qt6/bin/moc "$(command -v moc || true)"; do
        if [ -n "$candidate" ] && [ -x "$candidate" ]; then
            MOC="$candidate"
            break
        fi
    done
    if [ -z "$MOC" ]; then
        echo "afo-security: moc is required to build the launcher host" >&2
        exit 1
    fi
    "$MOC" "$SECURITY_DIR/src/SecurityBackend.h" -o "$SECURITY_DIR/.build/moc_SecurityBackend.cpp" || {
        echo "afo-security: moc failed" >&2
        exit 1
    }
    # shellcheck disable=SC2046
    g++ -fPIC -O2 "$SECURITY_DIR"/src/main.cpp "$SECURITY_DIR"/src/SecurityBackend.cpp \
        "$SECURITY_DIR"/.build/moc_SecurityBackend.cpp \
        $(pkg-config --cflags --libs Qt6Core Qt6Gui Qt6Qml Qt6Quick) \
        -o "$BIN" || {
        echo "afo-security: build failed (need g++, qt6-base-dev, qt6-declarative-dev)" >&2
        exit 1
    }
fi

exec "$BIN" "$SECURITY_DIR/Main.qml"
