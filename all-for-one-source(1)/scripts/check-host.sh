#!/bin/sh
set -u

fail=0
printf 'Host: '
uname -srm
if [ -r /etc/os-release ]; then
  grep -E '^(PRETTY_NAME|VERSION_CODENAME)=' /etc/os-release || true
fi

for tool in git python3 lb debootstrap mksquashfs xorriso qemu-system-x86_64 qemu-system-aarch64; do
  if command -v "$tool" >/dev/null 2>&1; then
    printf 'OK      %s\n' "$tool"
  else
    printf 'MISSING %s\n' "$tool"
    fail=1
  fi
done

printf '\nDisk space:\n'
df -h . | tail -n 1
printf '\nReference build host: Debian 13, 16 GB RAM minimum, 150 GB free disk.\n'
exit "$fail"
