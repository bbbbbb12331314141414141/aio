#!/bin/sh
# filesystem-exercise.sh — build (if needed) and run the FileModel CLI
# harness, which performs real create/rename/copy/move/trash/delete/sort/
# filter/navigation operations in a fresh temp dir and asserts on disk.
# Usage: tests/filesystem-exercise.sh
set -e
DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BUILD=/tmp/afo-files-test-build
mkdir -p "$BUILD"
cd "$BUILD"
qmake6 "$DIR/tests/test.pro" >/dev/null
make -s
./afo-files-test
