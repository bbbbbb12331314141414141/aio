#!/bin/sh
# run.sh — build and run the SecurityBackend QtTest harness.
# Uses the same approach as afo-security.sh: moc + g++ + pkg-config,
# Debian packages only (g++, qt6-base-dev). Nothing is installed.
set -eu

TESTS_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
SECURITY_DIR="$TESTS_DIR/.."
BUILD_DIR="${AFO_SECURITY_TEST_BUILD:-/tmp/afo-security-test-build}"
mkdir -p "$BUILD_DIR"

MOC=""
for candidate in /usr/lib/qt6/libexec/moc /usr/lib/qt6/bin/moc "$(command -v moc || true)"; do
    if [ -n "$candidate" ] && [ -x "$candidate" ]; then
        MOC="$candidate"
        break
    fi
done
if [ -z "$MOC" ]; then
    echo "run.sh: moc is required to build the test harness" >&2
    exit 1
fi

"$MOC" "$SECURITY_DIR/src/SecurityBackend.h" -o "$BUILD_DIR/moc_SecurityBackend.cpp"
"$MOC" "$TESTS_DIR/test_backend.cpp" -o "$BUILD_DIR/test_backend.moc"

# shellcheck disable=SC2046
g++ -fPIC -O2 "$TESTS_DIR/test_backend.cpp" "$SECURITY_DIR/src/SecurityBackend.cpp" \
    "$BUILD_DIR/moc_SecurityBackend.cpp" \
    -I"$TESTS_DIR" -I"$BUILD_DIR" \
    $(pkg-config --cflags --libs Qt6Core Qt6Test) \
    -o "$BUILD_DIR/test-backend"

exec "$BUILD_DIR/test-backend" "$@"
