#!/bin/sh
set -eu

arch="${1:-}"
image="${2:-}"
case "$arch" in
  amd64) qemu=qemu-system-x86_64; firmware=/usr/share/OVMF/OVMF_CODE_4M.fd ;;
  arm64) qemu=qemu-system-aarch64; firmware=/usr/share/AAVMF/AAVMF_CODE.fd ;;
  *) echo "Usage: $0 <amd64|arm64> <image.iso> [--dry-run]" >&2; exit 2 ;;
esac
[ -n "$image" ] || { echo "Missing image path" >&2; exit 2; }
dry_run="${3:-}"

if [ "$arch" = arm64 ]; then
  set -- "$qemu" -machine virt -cpu cortex-a72 -m 8192 -smp 4     -bios "$firmware" -cdrom "$image" -boot d
else
  set -- "$qemu" -machine q35 -m 8192 -smp 4     -bios "$firmware" -cdrom "$image" -boot d
fi

if [ "$dry_run" = "--dry-run" ]; then
  printf '%s\n' "$*"
  exit 0
fi
command -v "$qemu" >/dev/null 2>&1 || { echo "$qemu is not installed" >&2; exit 1; }
[ -r "$firmware" ] || { echo "UEFI firmware not found: $firmware" >&2; exit 1; }
[ -r "$image" ] || { echo "Image not found: $image" >&2; exit 1; }
exec "$@"
