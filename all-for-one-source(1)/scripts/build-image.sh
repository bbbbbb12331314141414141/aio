#!/bin/sh
set -eu

arch="${1:-}"
case "$arch" in
  amd64|arm64) ;;
  *) echo "Usage: $0 <amd64|arm64>" >&2; exit 2 ;;
esac

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
"$root/scripts/prepare-live-build.sh" "$arch"
cd "$root/build/$arch/live-build"

if ! command -v lb >/dev/null 2>&1; then
  echo "live-build (lb) is not installed. Use a Debian 13 build host." >&2
  exit 1
fi

# live-build normally needs root for chroot mounts and image assembly.
if [ "$(id -u)" -ne 0 ]; then
  echo "Re-running lb build with sudo..." >&2
  exec sudo lb build
fi
exec lb build
