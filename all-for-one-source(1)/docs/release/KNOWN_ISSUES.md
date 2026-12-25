# All For One Alpha 0.1 — known issues

Date: 2026-12-13 (AMD64 boot-to-live-desktop, full Calamares install, and reboot into the installed system proven by Adrian in VirtualBox EFI; ARM64 boot/install pending). This is an engineering alpha, not a production release.
Do not use it as your only system, and do not install it on a disk with
data you cannot lose.

## Images covered

| Arch | File | Size (bytes) | Packages | SHA-256 |
|---|---|---:|---:|---|
| AMD64 | `all-for-one-0.1-amd64-amd64.hybrid.iso` | 2,564,407,296 | 2,067 | `2510dba3ae04d2feae92430f8875008c58bc85d47f64d12088c864d499d40c0b` |
| ARM64 | `all-for-one-0.1-arm64-arm64.hybrid.iso` | 4,138,563,584 | 1,833 | `10f4111bdbbd4983a0b31d0910062f4bc1be87303bd7997c1e603d5ad6449eb4` |

Checksums: `docs/release/SHA256SUMS`. Package manifests:
`packages.txt` (AMD64, 2,067), `packages-arm64.txt` (ARM64, 1,833).
SBOMs: `sbom.cdx.json` (2,067 components), `sbom-arm64.cdx.json`
(1,833 components).

Both images are Debian 13 (Trixie) based with KDE Plasma 6.3.6 and
kernel 6.12.121. Debian maintains the kernel, base system, KDE,
drivers, firmware and applications; AFO does not fork, patch, rebuild,
replace, or shadow Debian packages.

## What is proven

- Both rebuilt images: contents verified in the squashfs —
  `LICENSE.md`/`SECURITY.md`, `afo-update`, `afo-owned-files`,
  `afo-upgrade-snapshot`, `afo-branding-update`, `afo-info`,
  `afo-daemon` shipped **disabled** (prototype: no D-Bus binding, no
  `afo-daemon` user yet), both polkit policies, branding config
  (GitHub `aio`, branch `main`, folder `all-for-one-source(1)/`),
  release manifest + SBOM, AFO Shield/firewall. Package lists are
  identical to the prior ISOs (AMD64 2,064; ARM64 1,833).
- AMD64: Steam present; shim/GRUB signed. **Boot-proven by Adrian
  in VirtualBox with EFI enabled, 2026-12-13** — Adrian reached
  the live desktop, **completed the Calamares installer, and
  rebooted into the installed system**. Filesystem choice,
  encryption, and SDDM-login specifics were not reported, so no
  claim is made for those details. The prior ISO `823fda44…` also booted
  under QEMU UEFI/Secure Boot firmware to Welcome.
- ARM64: all five AFO launchers are AArch64 ELF binaries,
  `shim-signed` and `grub-efi-arm64-signed` present, no Steam
  (Debian has no native ARM64 Steam client; AFO does not fake one).
  **ARM64 boot remains unproven.**

## Known issues / not yet proven

1. **Install matrix mostly unproven.** One AMD64 Calamares
   install completed and rebooted into the installed system
   (Adrian, VirtualBox EFI, 2026-12-13; filesystem/encryption
   choices not reported). ARM64 install is unproven, and LUKS2,
   Btrfs, dual-boot and failed-install flows remain
   configuration-level only, not live-proven.
2. **Boot firmware.** The current AMD64 ISO is BIOS+UEFI hybrid
   (syslinux/isolinux alongside grub-efi; the hybrid config was
   already in the source tree before this rebuild), so VirtualBox
   should boot it in either mode — BIOS-mode boot of this hash is
   not yet proven. The prior AMD64 ISO was UEFI-only: VirtualBox
   default legacy BIOS reported "no bootable media found"
   (Adrian, 2026-12-13), fixed by VM Settings → System →
   Motherboard → **Enable EFI (special OSes only)**. ARM64 remains
   UEFI-only. Secure Boot is not a VirtualBox default and is not
   required.
   ARM64 boot remains unproven (static structure verified: UEFI
   El Torito image, signed shim/GRUB, kernel/initrd/squashfs
   present; QEMU run aborted by a host memory guard).
2b. **Black screen after splash on installed AMD64 (VirtualBox).**
   Reported by Adrian 2026-12-13 evening: installed system, black
   after the Plymouth splash, cursor visible and static, Ctrl+Alt+F3 dead (no TTY), GRUB menu reachable — a hard graphics/KMS freeze.
   Likely cause: the SDDM greeter ran on Wayland
   (`DisplayServer=wayland`, kwin_wayland) and did not paint in
   VirtualBox; the AFO theme itself is navy, so a loaded greeter
   would not be black. Contributing stall: AFO Shield on-access
   waited forever for a ClamAV socket that cannot exist before the
   first signature download, holding graphical.target/Plymouth
   quit. **Fix in the current AMD64 ISO (`741bd267…`):** greeter
   defaults to X11 (`DisplayServer=x11`) and the default session
   is Plasma X11 (Wayland remains selectable), Shield on-access is condition-skipped until signatures
   exist with a bounded wait, and freshclam gets a 15-minute
   first-download timeout. **Recovery on an affected install:**
   at GRUB press `e`, remove `quiet splash`, add
   `nomodeset plymouth.enable=0 systemd.unit=multi-user.target`,
   boot to a TTY, log in, then
   `sudo sed -i 's/DisplayServer=wayland/DisplayServer=x11/' /etc/sddm.conf.d/10-afo.conf`
   then `sudo update-grub` is not needed for that edit;
   reboot normally. The current image also pins
   `GRUB_GFXMODE=800x600`/`GRUB_GFXPAYLOAD_LINUX=keep` and add an
   'All For One (safe graphics, recovery)' GRUB entry
   (`nomodeset plymouth.enable=0`; pick Plasma (X11) at login).
   Follow-up 2026-12-13: with the greeter working, login looped
   back to the greeter — the default Plasma **Wayland** session
   failed to start in VirtualBox (and cannot start under
   nomodeset at all). Source fix: default session is now Plasma
   **X11** (`Session=plasmax11`, Calamares defaultDesktopEnvironment
   likewise); Wayland remains selectable at login. On an affected
   install, pick "Plasma (X11)" in the session selector before
   logging in, or from a TTY:
   `sudo sed -i 's/Session=plasma$/Session=plasmax11/' /etc/sddm.conf.d/10-afo.conf`
   and clear any remembered Wayland session in
   `/var/lib/sddm/state.conf`. Diagnostics:
   `journalctl -b -u sddm -u afo-shield-onaccess --no-pager`.
   VirtualBox: Settings → Display → Graphics Controller **VMSVGA**,
   video memory ≥64 MB; try 3D acceleration off if the session
   still blacks out. TTY login loop on the affected install:
   boot the live ISO, mount the installed root, and check account,
   home ownership and previous-boot journal
   (`journalctl --root=/mnt -b -1 -p err`); the installer now runs
   `afo-target-verify` and fails loudly instead of shipping an
   unloginable user (it never resets a valid password).
   Proof level for `741bd267…`: QEMU UEFI Secure Boot firmware
   auto-booted through GRUB to the Plymouth splash with no key
   press, then the test was aborted when host MemAvailable fell
   below 100 MB — desktop/login on this hash are NOT yet proven
   here. The ARM64 ISO predates this fix (shared config changes
   are in source, not in the ARM64 image).
2c. **VMware install: boot-partition error, nothing installed to
   the virtual disk (Adrian, 2026-12-14).** The installer launched,
   errored creating the boot partition, forced manual partitioning,
   then appeared to complete without installing to the disk.
   Likely cause: the VM booted the hybrid ISO in legacy BIOS mode
   (a VMware default for several guest types). Automated GPT
   partitioning then needs a bios_grub partition, a hand-made ESP
   does not help in BIOS mode, and the image shipped no
   `grub-pc-bin`, so Calamares' bootloader step
   (`grub-install --target=i386-pc`) had no i386-pc GRUB to install.
   Fix in current AMD64 ISO `2510dba3…`: `grub-pc-bin` (Debian) added to the AMD64 image (2,067 packages; QEMU SeaBIOS boot to Plymouth splash proven 2026-12-14, desktop/install of this hash not yet proven — Adrian VMware/VirtualBox retest is the fastest proof)
   alongside grub-efi/shim, with regression tests pinning the ESP
   layout, both GRUB targets, and no hardcoded disk device
   (SATA/SCSI/NVMe/virtio all handled by Calamares detection).
   **VMware guidance:** VM Settings -> Options -> Advanced ->
   Firmware type **UEFI** (Secure Boot off is fine); virtual disk
   on **SATA** (NVMe/SCSI should work, SATA is the proven path);
   3D graphics on. Then use "Erase disk" automated partitioning.
   **Manual layout if you partition by hand (UEFI):** GPT table;
   512 MiB FAT32 partition, flags **esp + boot**, mount point
   `/boot/efi`; root partition ext4, mount point `/`; optional
   swap. In BIOS mode instead: GPT, small unformatted partition
   flagged **bios_grub**, root ext4 mounted `/`, no ESP.

2d. **VMware installed first boot black-with-cursor; safe-graphics
   entry broken (Adrian, 2026-12-15, ISO `2510dba3…`).** Install
   completed in VMware (2c fix works); first boot black screen,
   cursor only. The 'safe graphics' GRUB entry then errored that
   `/boot/vmlinuz` could not be found: the generator script
   (`/etc/grub.d/41_afo_safe_graphics`) emitted unversioned
   `/boot/vmlinuz` + `/boot/initrd.img`, which do not exist on
   Debian (symlinks are at `/vmlinuz`, `/initrd.img`; real files
   are versioned). Fixed in source: the generator probes the
   newest `/boot/vmlinuz-<version>` with matching initrd at
   grub-mkconfig time, makes paths relative to the filesystem
   root (btrfs `/@` subvolume safe, adds `rootflags`), and emits
   nothing rather than a broken entry if no kernel is found.
   Also `open-vm-tools` + `open-vm-tools-desktop` (Debian) added
   to the AMD64 image — they were missing. Root cause of the
   black-with-cursor itself: default session is Plasma X11 but
   `kwin-x11` was not in the image (only `kwin-wayland`), so the
   X11 session had no window manager/compositor. `kwin-x11`
   (Debian) added to `desktop.list.chroot` with a regression
   test pinning both compositors. **Recovery on the
   affected install:** at GRUB highlight the normal entry, press
   `e`, append `nomodeset plymouth.enable=0` to the `linux` line
   (kernel path there is already correct), Ctrl+X to boot; or
   edit the safe-graphics entry's paths to
   `/boot/vmlinuz-6.12.121+deb13-amd64` and
   `/boot/initrd.img-6.12.121+deb13-amd64`. Once in:
   `sudo apt install kwin-x11 open-vm-tools open-vm-tools-desktop`, then
   pull the fixed generator via branding update / next ISO and
   `sudo update-grub`.

2e. **VMware installed boot still black-with-cursor BEFORE login,
   TTY also blank (Adrian, 2026-12-19, ISO `4d7c3320…`).** The
   kwin-x11/open-vm-tools/safe-graphics fixes did not cure it.
   Adrian's hypothesis — locked root account breaks D-Bus — was
   checked and does not hold: root locked (`setRootPassword:
   false`, created user in sudo) is normal Debian; the system
   bus runs as `messagebus`, the user bus is per-user, and the
   image ships dbus/dbus-daemon/dbus-user-session, polkitd,
   accountsservice, libpam-systemd, SDDM X11 greeter
   (`DisplayServer=x11`), Plasma X11 + kwin-x11,
   xserver-xorg-video-vmware, mesa, open-vm-tools(-desktop),
   with dbus.socket enabled in sockets.target (system and
   user) and no AFO unit masking dbus/logind. The AFO SDDM
   theme also loads clean under Debian 13's sddm-greeter-qt6
   test mode. Because the failure is pre-login and VT switch
   shows no getty, the likely layer is the vmwgfx/KMS
   framebuffer handoff (Plymouth -> SDDM X server) in VMware,
   not accounts/D-Bus/session. **Recovery/diagnosis:** GRUB
   `e` on the normal entry, remove `quiet splash`, append
   `nomodeset plymouth.enable=0 systemd.unit=multi-user.target`,
   Ctrl+X. If a TTY login appears, log in and capture
   `systemctl status sddm dbus systemd-logind --no-pager`,
   `journalctl -b -p err --no-pager`, `loginctl`, `id`,
   `ls -la /run/user`, `systemctl --user status dbus`.
   Also try the 'safe graphics' entry and toggling VMware
   3D acceleration. **Update 2026-12-19 (Adrian's boot
   screenshot): `dbus.service` FAILED (socket listening OK),
   `afo-firewall.service` and `power-profiles-daemon` failed
   with it, sddm started, Xorg running, graphical.target
   reached, then stuck/black. Adrian was right about D-Bus.**
   Root cause found in the image: `/etc/machine-id` shipped
   empty mode `0660 root:root` (build-umask leak; `/etc/hosts`
   0660, `/etc/os-release` 0640 likewise) and
   `/var/lib/dbus/machine-id` missing. Live boot masks it
   (systemd bind-mounts a transient 0444 machine-id), but on
   the installed system Calamares `machineid` writes the ID
   into the 0660 file and dbus-daemon, running as
   `messagebus`, cannot read its machine UUID, so the system
   bus dies and firewalld/power-profiles/SDDM-logind are
   crippled. No AFO dbus policy confs ship; all Debian dbus
   confs in the image parse as valid XML. **Fix in source:**
   0230 permissions hook chmods machine-id/hosts/os-release/
   adjtime 0644 and creates the `/var/lib/dbus/machine-id`
   symlink; `afo-target-verify` re-asserts on the target
   (generates ID if empty, chmod 0644, symlink, verifies
   `messagebus` can read it, fails install loudly otherwise).
   Regression tests pin both. **In-place recovery on the
   affected install:** GRUB `e`, append
   `systemd.unit=multi-user.target` (add
   `nomodeset plymouth.enable=0` if no TTY), log in, then
   `sudo chmod 0644 /etc/machine-id && sudo ln -sf /etc/machine-id /var/lib/dbus/machine-id && sudo systemctl restart dbus`
   and reboot. Diagnostics: `journalctl -b -u dbus --no-pager`,
   `systemctl status dbus display-manager sddm --no-pager`,
   `ls -la /etc/machine-id /var/lib/dbus/`.
   **Update 2026-12-19 evening (Adrian, ISO `bacd1700…`): the
   fail-loud verify broke the install itself** — Calamares
   "Installation Failed", `afo-target-verify` exit 1:
   `runuser: failed to execute test: Permission denied`,
   `messagebus cannot read /etc/machine-id`, `pwck reports
   issues`. The chmod repair had worked; the check was
   impossible: `messagebus`'s shell is `/usr/sbin/nologin`, so
   runuser can never execute `test` as that user. pwck noise is
   benign stock Debian (missing spool dirs lp/news/uucp/
   www-data/list/irc, exit 2). **Fix:** verify repairs first
   (passwd/group/hosts/hostname/os-release/machine-id 0644,
   shadow/gshadow 0640 root:shadow, sudoers 0440, dbus symlink,
   removes `/etc/debian_chroot`), verifies machine-id by mode
   bits, pwck warning-only; repairable perms never fail an
   install. Same rebuild (Adrian): no Discover (manifest +
   apt pin `afo-no-discover` + hook purge; AFO Store is the
   store), LibreOffice/VLC/Ghostwriter preinstalled (Ark/
   Okular/Spectacle already were; VS Code stays Flatpak via
   Store — not in Debian, no Microsoft repo), Flathub remote
   preconfigured system-wide (shipped `.flatpakrepo` + GPG
   key, registered at build), ClamAV silent at startup:
   freshclam enabled at boot -> downloads signatures -> starts
   clamav-daemon + on-access (first boot needs network for
   signatures; no Shield GUI autostart/popup). New AMD64 ISO
   `b84b8c5c…22a4` (3,268,362,240 B, 2,332 packages);
   install/login/desktop of this hash unproven, awaiting
   Adrian's VMware retest.
3. **Real hardware untested.** All evidence is QEMU/TCG in a VM.
   No physical AMD64 or ARM64 machine has run these images.
4. **ClamAV live behaviour unproven.** Packages and AFO Shield wiring
   are present, but live signature download, daemon/on-access
   scanning and quarantine have not been proven on a real network.
   Shield is signature-based only; on-access prevention is off by
   default.
5. **Snap live install unproven.** snapd is present; installing a
   Snap in the live/installed system has not been proven.
6. **PipeWire / NetworkManager / Bluetooth live behaviour unproven.**
   Packages are present (PipeWire 1.4.2, NetworkManager 1.52.1,
   bluez 5.82); audio, networking and Bluetooth have not been
   verified live end-to-end.
7. **Unsigned update channels.** The branding/assets updater fetches
   from an unsigned GitHub repository (HTTPS + allowlist + explicit
   approval only; downloads are never executed). The AFO-original
   package repository snapshot is unsigned by design and must not be
   published or added to an image until Adrian creates the offline
   signing key (see `packaging/README.md` and
   `docs/security/KEY_ROTATION.md`). Debian packages and security
   updates come only from Debian's signed APT metadata.
8. **Phase D/E wiring is in-image, but still prototype-grade.**
   The rebuilt ISOs contain `LICENSE.md`/`SECURITY.md`, the Phase D
   tools and Phase E production wiring (squashfs-verified). The
   Phase E `afo-*` `.deb`s are not installed packages (package lists
   unchanged) and the unsigned AFO repo snapshot is not in the
   images. `afo-daemon` ships disabled (no D-Bus binding, no
   `afo-daemon` user yet).
9. **Prototypes are prototypes.** `afo-daemon` has no D-Bus binding
   and is dry-run only; `afo-update` apply refuses; the owned-files
   generator is not wired into Calamares install. The Trixie → Forky
   upgrade is untested (Forky is not frozen as of 2026-12-12).
10. **Maintainer placeholder.** Package metadata uses
    `maintainer@example.invalid` until Adrian chooses a real address.
11. **SDDM login screen / installed-system details** (installed GRUB
    theme, first-boot login specifics) were not reported from
    Adrian's completed AMD64 install, so they remain unverified in
    detail. BIOS/MBR install is not supported in practice
    (EFI-only layout).
12. **Performance figures from QEMU/TCG** (multi-minute boots) do not
    predict real-hardware performance.

## Security reporting

Use GitHub native private vulnerability reporting on
`bbbbbb12331314141414141/aio` (enabled by Adrian 2026-12-12). See
`SECURITY.md`. Never commit private signing keys, passwords, tokens,
or recovery secrets.

   **Update 2026-12-20 (Adrian, ISO b84b8c5c): install completes,
   live/installer paints, FIRST BOOT installed still black-with-
   cursor, TTY blank; VMware 3D acceleration OFF and ON both fail.**
   Generic AMD/Intel drivers cannot help inside VMware (virtual GPU
   is SVGA3D/vmwgfx, not host GPU) and were already present via
   xserver-xorg-video-all (amdgpu/intel/nouveau/qxl/vesa/fbdev/
   vmware) + Mesa vmwgfx DRI + firmware-linux. Live-vs-installed
   diff: live autologin bypasses the SDDM greeter entirely, so a
   greeter GL failure fits; installed GRUB quiet splash +
   gfxmode 800x600 keep. Fix attempt in b3c07451: explicit
   xserver-xorg/-video-all/-vesa/-fbdev/libgl1-mesa-dri in amd64
   manifest, xorg.conf.d MatchDriver vmwgfx -> modesetting+glamor
   (legacy vmware DDX bypassed, real hardware untouched), SDDM
   GreeterEnvironment software GL/QtQuick (greeter only).
   Recovery/diagnosis unchanged: safe-graphics entry, or GRUB e
   remove quiet splash append nomodeset plymouth.enable=0
   systemd.unit=multi-user.target; then journalctl -b -u sddm,
   systemctl status dbus sddm, ls -la /etc/machine-id, cat
   /var/log/Xorg.0.log. Boot/install/login of b3c07451 unproven.

   **Update 2026-12-24 (Adrian, ISO 60b8deed): ROOT CAUSE FOUND.**
   Install completed; first boot stalled after Plymouth quit
   (FAILED afo-shield-freshclam + power-profiles-daemon, blinking
   cursor), TTY login bounced instantly. Journal from his install:
   dbus.service exited status=200/CHDIR as messagebus — shipped
   image root "/" was drwxrws--- (2770 build-umask leak), so
   non-root services could not traverse /. In-place chmod 755 /
   (+/opt 755, /tmp 1777) fixed dbus/TTY. Then Xorg.0.log proved
   the Dec-20 vmwgfx snippet invalid: MatchDriver is not a valid
   Device-section keyword; Xorg parse error, no screens. Removing
   the snippet made greeter paint and desktop paint after login
   (legacy vmware DDX). Fixes applied across source 2026-12-24:
   0230 hook + afo-target-verify normalize /, /opt, /tmp, /root,
   Xorg parents, /var/lib/sddm ownership; vmwgfx snippet removed;
   freshclam timer-only (OnBootSec=5min, no boot enablement, so it
   cannot hold graphical.target); Welcome Install button live-only;
   live display name corrected AIO -> AFO Live User. Rebuilt ISO
   pending Adrian's VMware retest; do not call first boot fixed
   until a clean install of the new ISO paints login+desktop
   without in-place repairs.

APT duplicate sources / _apt lists (2026-12-24): live-build's archives
stage regenerates /etc/apt/sources.list and recreates
/var/lib/apt/lists after the chroot hooks run, undoing hook-level
fixes in the image (installed systems were repaired by
afo-target-verify). The extracted live-build tool is patched
(sourcelist.sh: skip duplicate sources.list when canonical
debian.sources ships; chroot_archives: lists 0755, partial
0700 _apt) so the image itself is correct in live and installed.
