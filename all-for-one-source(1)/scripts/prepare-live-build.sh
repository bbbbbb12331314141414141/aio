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
# BIOS boot (amd64 only): isolinux config override with auto-boot timeout.
# The amd64 ISO carries both syslinux (BIOS) and grub-efi (UEFI) so it
# boots in VirtualBox's default BIOS mode as well as UEFI. ARM64 has no
# BIOS/isolinux and stays grub-efi only.
if [ "$arch" = "amd64" ]; then
  mkdir -p "$tree/config/bootloaders/isolinux"
  cp "$root"/build/common/bootloaders/isolinux/* "$tree/config/bootloaders/isolinux/"
fi
cp "$root"/build/common/hooks/live/*.hook.chroot "$tree/config/hooks/live/"
cp -R "$root/build/common/includes.chroot/." "$tree/config/includes.chroot/"
# Files that must land BEFORE package installation (apt pin blocking
# plasma-discover, which plasma-desktop Recommends). live-build
# copies config/includes.chroot_before_packages into the chroot
# before installing packages; includes.chroot lands after.
if [ -d "$root/build/common/includes.chroot_before_packages" ]; then
  mkdir -p "$tree/config/includes.chroot_before_packages"
  cp -R "$root/build/common/includes.chroot_before_packages/." \
        "$tree/config/includes.chroot_before_packages/"
fi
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

# Phase D/E wiring must survive preparation on BOTH architectures
# (all new payload is scripts/text, arch-independent; per-arch
# launchers under build/<arch>/includes.chroot are untouched).
# includes.chroot and hooks are copied wholesale above -- verify the
# Phase D/E files actually landed, fail loudly if the wiring regressed.
for rel in usr/local/bin/afo-update usr/local/bin/afo-owned-files \
           usr/local/bin/afo-upgrade-snapshot \
           usr/lib/afo/afo-daemon/afo_daemon.py \
           usr/lib/afo/afo-daemon/afo-daemon \
           usr/lib/afo/afo-daemon/README.md \
           etc/systemd/system/afo-daemon.service \
           usr/share/polkit-1/actions/org.allforone.daemon.policy \
           usr/share/polkit-1/actions/org.allforone.policy \
           usr/share/afo/LICENSE.md usr/share/afo/SECURITY.md \
           usr/share/doc/afo/AFO_DAEMON.md; do
  if [ ! -f "$tree/config/includes.chroot/$rel" ]; then
    echo "prepare-live-build: Phase D/E file missing after copy: $rel" >&2
    exit 1
  fi
done
if [ ! -f "$tree/config/hooks/live/0240-afo-production.hook.chroot" ]; then
  echo "prepare-live-build: 0240-afo-production hook missing after copy" >&2
  exit 1
fi
chmod +x "$tree/config/includes.chroot/usr/local/bin/afo-update" \
         "$tree/config/includes.chroot/usr/local/bin/afo-owned-files" \
         "$tree/config/includes.chroot/usr/local/bin/afo-upgrade-snapshot" \
         "$tree/config/includes.chroot/usr/lib/afo/afo-daemon/afo_daemon.py" \
         "$tree/config/includes.chroot/usr/lib/afo/afo-daemon/afo-daemon"
# afo-daemon ships disabled: preparation must not create enablement.
if [ -e "$tree/config/includes.chroot/etc/systemd/system/multi-user.target.wants/afo-daemon.service" ]; then
  echo "prepare-live-build: afo-daemon must ship disabled" >&2
  exit 1
fi

printf 'Prepared %s live-build tree at %s\n' "$arch" "$tree"
