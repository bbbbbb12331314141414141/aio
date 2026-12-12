#!/bin/sh
set -eu

arch="${1:-}"
case "$arch" in
  amd64|arm64) ;;
  *) echo "Usage: $0 <amd64|arm64>" >&2; exit 2 ;;
esac

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
tree="$root/build/$arch/live-build"
mkdir -p "$tree/config/package-lists" "$tree/config/hooks/live" "$tree/config/includes.chroot" "$tree/config/rootfs"
# Build-host fakeroot helper (used only in restricted VMs) must not ship.
printf 'opt/fakeroot-lib\n' > "$tree/config/rootfs/excludes"

for list in "$root"/build/common/packages/*.list.chroot; do
  cp "$list" "$tree/config/package-lists/"
done
cp "$root"/build/$arch/packages/*.list.chroot "$tree/config/package-lists/"
# GRUB live-boot config override (sets the auto-boot timeout; see
# build/common/bootloaders/grub-pc/config.cfg). live-build copies
# config/bootloaders/grub-pc/* over its stock templates at build time.
mkdir -p "$tree/config/bootloaders/grub-pc"
cp "$root"/build/common/bootloaders/grub-pc/* "$tree/config/bootloaders/grub-pc/"
cp "$root"/build/common/hooks/live/*.hook.chroot "$tree/config/hooks/live/"
cp -R "$root/build/common/includes.chroot/." "$tree/config/includes.chroot/"
if [ -d "$root/build/$arch/includes.chroot" ]; then
  cp -R "$root/build/$arch/includes.chroot/." "$tree/config/includes.chroot/"
fi
mkdir -p "$tree/config/includes.chroot/etc/calamares/branding"
cp "$root/installer/calamares/settings.conf" "$tree/config/includes.chroot/etc/calamares/settings.conf"
cp -R "$root/installer/calamares/branding/afo" "$tree/config/includes.chroot/etc/calamares/branding/"

mkdir -p "$tree/config/includes.chroot/usr/local/bin"
cp "$root/system/afo-info/afo-info.py" "$tree/config/includes.chroot/usr/local/bin/afo-info"
chmod +x "$tree/config/includes.chroot/usr/local/bin/afo-info" "$tree/auto/config"
for hook in "$tree"/config/hooks/live/*.hook.chroot; do
  [ -f "$hook" ] && chmod +x "$hook"
done

printf 'Prepared %s live-build tree at %s\n' "$arch" "$tree"
