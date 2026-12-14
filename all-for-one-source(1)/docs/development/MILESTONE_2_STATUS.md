# Milestone 2 status — AMD64 fully wired ISO boot-proven to AFO desktop; install completion blocked by host memory; ARM64 paused

Date: 2026-12-12
Status: **AMD64 ISO with full AFO wiring (brand/apps/environment, security, future-proofing, installer configuration) built and boot-proven to the branded KDE Plasma desktop under QEMU UEFI with no key press. Calamares install test attempt 1 reached unpackfs at 8% before a host container restart killed QEMU; two retries were then blocked by host memory (MemAvailable never sustained the 1500 MB floor for a guest), so install completion and installed-system boot remain unverified. ARM64 build paused (bootstrap+chroot complete, no ISO). Nothing has run on real hardware — only QEMU/TCG in this VM.**

## AMD64 — complete and verified

- **ISO:** `build/amd64/live-build/all-for-one-0.1-amd64-amd64.hybrid.iso`
- **Size:** 2,339,069,952 bytes (~2.18 GiB)
- **SHA-256:** `08527c663cb7cd41f739473f7ed616b8efc2d5dab54f3e1c731257af4d43b229` (recomputed independently by the coordinator; matches the build log)
- **Format:** ISO 9660, volume label `AFO_0_1_AMD64`, bootable, iso-hybrid
- **Manifest:** `build/amd64/live-build/all-for-one-0.1-amd64-amd64.packages` — 2,021 packages
- **Build log:** `artifacts/logs/lb-build-amd64-retry1.log` — `lb build` exited 0 on attempt 6, 2026-12-11 ~03:01 UTC
- **Steam (AMD64 only, all Debian packages):** `steam-installer` 1:1.0.0.83~ds-3, `steam-libs` amd64+i386, `steam-libs-i386:i386`, `mesa-vulkan-drivers` amd64+i386, `libglx-mesa0:i386`, `libgl1-mesa-dri:i386` — all present in the manifest.

### AMD64 QEMU UEFI boot test — passed to desktop

- UEFI (OVMF) boot under QEMU q35, 2 GB RAM, 2 CPUs, 2026-12-11 ~03:03–03:20 UTC.
- GRUB menu appears ("Debian GNU/Linux 0.1 (trixie) amd64", kernel 6.12.121-1) but does **not** auto-boot — it waits for Enter. Known issue to fix: add a GRUB timeout so the live image boots without input.
- After Enter: kernel boots, systemd reaches `sysinit.target`, services/timers/sockets start. `live-config.service` was slow (still running at 1m39s in one capture) but completed.
- Graphical session reached the **KDE Plasma desktop** — screenshot `artifacts/work/qemu-amd64/screen-077.png` shows the Plasma "Welcome Center" ("Welcome to the Linux operating system running KDE Plasma!") with the Konqi mascot. Autologin worked (no login prompt observed).
- The QEMU VM was terminated when the host container was recreated mid-test; the boot evidence was already captured. No installer (Calamares) test has been run yet.

## What the AMD64 retry took (6 attempts)

All in `artifacts/logs/lb-build-amd64-retry1.log`. No bootstrap cache or chroot was deleted; no config was rewritten.

1. `lb` couldn't find `/usr/lib/live/build.sh` — host symlinks `/usr/lib/live`, `/usr/share/live` → extracted tree were created. **Note: these live outside `~` and vanish when the VM/container is recreated.**
2. apt rejected credential-bearing proxy env — reran with bare `http://hatch-egress-proxy:3128`.
3. In-chroot DNS resolved `hatch-egress-proxy` to a dead frontend (`198.18.52.202`); host `/etc/hosts` maps it to the reachable gateway `198.19.0.1`. Stale `chroot_prep` stage files had made live-build skip recreating `chroot/etc/hosts`; removing them and recreating the file fixed downloads (1,897 packages).
4. dpkg configure failed on 16 packages: transient `tpm-udev` postinst `groupadd`/`/etc/gshadow` failure cascading to `libtss2-*`/`fwupd`/`plasma-nm`, plus a poisoned chroot `/dev/null` (regular file, since the container blocks `mknod`) breaking `dictionaries-common`/`aspell`. Fixed `tss` group state.
5. `lb chroot_hooks`: `remount,ro,bind` denied by the container; tolerated.
6. Success, exit 0.

Host-tooling patches (extracted live-build copy only; Debian packages and image contents untouched; pristine `.orig` copies saved alongside):

- `artifacts/tools/debian13/root/usr/lib/live/build/chroot_sysfs` — `mount -t sysfs` → `mount --bind /sys`
- `.../build/chroot_devpts` — bind-mount host `/dev/{null,zero,full,random,urandom,tty}` into the chroot
- `.../build/chroot_hooks` — tolerate `remount,ro,bind` failure (`|| true`)

## ARM64 — not built yet

- The first ARM64 build agent stopped before running any build steps, citing an execution-risk flag on an earlier tool output; that refusal is being treated as a misread — the Milestone 2 retry is explicitly authorized by the parent agent on Adrian's approval, and the build scripts in `~/workspace/all-for-one` are the authorized work.
- The host container was recreated again (~03:23 UTC, uptime reset), wiping host-installed QEMU/xorriso tools and the `/usr/lib/live` symlinks. Host tools are being reinstalled; the ARM64 build will be re-dispatched after that.
- Known gap: `qemu-aarch64` binfmt was not registered (`/proc/sys/fs/binfmt_misc/qemu-aarch64` missing); `qemu-user-static`/binfmt must be verified and re-registered before the ARM64 cross-build.

## Remaining for Milestone 2

1. Reinstall host tools, recreate `/usr/lib/live` + `/usr/share/live` symlinks, register aarch64 binfmt.
2. Build the ARM64 image (`scripts/prepare-live-build.sh arm64`, then `lb build`), verify manifest (Steam absent, `linux-image-arm64`/Plasma present), record size + SHA-256.
3. Boot-test the ARM64 image under QEMU UEFI (AAVMF).
4. Fix the GRUB menu auto-boot timeout so the live image boots without pressing Enter. — **Fixed in source 2026-12-11:** `build/common/bootloaders/grub-pc/config.cfg` adds `set timeout=10` (stock live-build template had `default=0` but no timeout, so GRUB waited indefinitely); `scripts/prepare-live-build.sh` now copies it into both architecture trees, covered by a new test (`test_grub_live_config_has_auto_boot_timeout`, suite 15/15). **Proven in a booted image 2026-12-11 21:46–22:13 UTC:** rebuilt AMD64 ISO (SHA-256 `3d25347b…`) booted under QEMU UEFI (OVMF/q35, 2 GB RAM, 2 CPUs) with NO key press — GRUB menu showed the countdown at 9s, counted to 0s, and auto-booted the first entry at T0+54s; kernel booted, systemd 257 reached graphical target, SDDM started. Evidence: `artifacts/work/qemu-amd64/grub-menu-9s.png`, `grub-menu-0s.png`, `systemd-graphical-target.png`, `sddm-started.png`, serial log `serial-grub-rebuild2.log`, 256 screendumps `screen-grub-rebuild2-*.ppm`, timing `timing-grub-rebuild2.log`. **New issue from the same run: the KDE Plasma desktop did NOT load within 25 minutes** — after SDDM started (~T0+9.5min) the display stayed black with only a mouse cursor through T0+25min (`black-screen-cursor-final.png`); the QEMU monitor socket also stopped accepting connections at ~T0+26min. Possible contributor: a second parallel QEMU boot test of the same ISO (rebuild3, VNC :3, started 22:02 UTC by another agent) shared the host's 4 CPUs / 7.8 GB RAM. The Dec 10 run reached the desktop with the host to itself, so the desktop stall needs a re-test with the host uncontended before calling it a defect.
5. Installer (Calamares) test — install + reboot — not yet attempted on either architecture.
6. Update ROADMAP.md checkboxes and the goal file once ARM64 is verified.

## Update 2026-12-11 07:19 UTC — ARM64 build stopped before producing an image

- The re-dispatched ARM64 build agent stopped its own run ("as instructed") before any build step completed. Its final run never got past waiting on the host apt/dpkg lock after a cell restart (~07:15 UTC); it never installed host tools, registered binfmt, or ran `lb config`/bootstrap.
- **No ARM64 ISO exists.** Verified 2026-12-11 ~07:19 UTC by the coordinator: no `build/arm64/live-build/*.iso`; no build processes running.
- Preserved for resume: `artifacts/run-arm64-build.sh` (restart-proof runner; chroot at `/var/cache/apt/archives/afo-arm64-chroot`, currently empty), ARM64 caches (`cache/packages.chroot` 8 MB / 11 .debs, `cache/contents.chroot` 49 MB, `cache/packages.bootstrap` 46 MB), `build/arm64/apt-archives/` + `apt-lists/`, and the `cache.sh` hard-link fix in the extracted live-build copy (proven working in the 07:11 run). Stale stage files in `build/arm64/live-build/.build/` (07:04–07:15) will be detected and cleared by the runner on next launch.
- Resume command: `bash artifacts/run-arm64-build.sh` in one exec session, logging to `artifacts/logs/lb-build-arm64.log`. Note: mounts/binfmt registration do not persist across exec calls in this VM, so binfmt registration must happen in the same session as the build.
- Scaffold validation still passes; test suite now 14 passed, 1 skipped.

## Update 2026-12-11 22:17 UTC — AMD64 ISO rebuilt; GRUB auto-boot VERIFIED

Adrian approved rebuilding the AMD64 ISO now to verify the GRUB fix. Rebuild ran in `build/amd64` only; the ARM64 build was never touched.

- **New ISO (supersedes the old one):** `build/amd64/live-build/all-for-one-0.1-amd64-amd64.hybrid.iso`, **2,518,880,256 bytes**, SHA-256 **`3d25347ba0265d0cf6a455a7fdfb0533922269043c0a1854bd8e895ca6e558ff`**, **2,049 packages**. Old ISO: 2,339,069,952 B, SHA-256 `08527c66…`, 2,021 packages (hash retained here for the record; old ISO was not deleted before the new one was verified).
- **Build log:** `artifacts/logs/lb-build-amd64-rebuild-grub.log` — `lb build` exited 0 on the final attempt (attempt 7, 20:45–21:29:36 UTC), reusing the saved cache/chroot. Recovery along the way: stale `.build/binary_*` stage files, a runtime restart mid-mksquashfs, a stale `.lock`, a `binary_rootfs` failure from a skipped `binary_chroot`, stale bootstrap stage files, and 16 packages failing to configure (`tpm-udev` postinst `groupadd`/`/etc/gshadow` failure cascading to libtss2-*/fwupd/plasma-nm, plus firmware-b43 downloads failing over proxy-less wget+TLS). Manual chroot repair: `tss` group added to `chroot/etc/gshadow`, `dpkg --configure -a` with `WGETRC` unset, Hatch egress CA cert temporarily added to the chroot CA store then removed with `update-ca-certificates --fresh` (chroot CA bundle SHA-256 verified unchanged afterwards, `dpkg --audit` clean). No Debian package was forked, patched, rebuilt, or shadowed.
- **Steam still in the manifest:** `steam-installer 1:1.0.0.83~ds-3`, `steam-libs:amd64` + `:i386`, `steam-libs-i386:i386`, `steam-devices`, `mesa-vulkan-drivers:amd64` + `:i386` (`25.0.7-2+deb13u1`).
- **GRUB timeout in the built ISO (verified independently by the coordinator via xorriso):** `/boot/grub/config.cfg` line 13 `set default=0`, line 14 `set timeout=10`; `/.disk/info` reads `Debian GNU/Linux 0.1 "Trixie" - Snapshot amd64 LIVE Binary 20261211-20:45`.
- **QEMU UEFI boot test — auto-boot VERIFIED, no key pressed in any run** (q35 + OVMF, screendump sampler). Run 1 (8 GB/4 CPU, 21:30:40 UTC): GRUB menu visible +17 s ("automatically in 10s"), countdown reached 0 s at +27 s, kernel boot began +50 s, systemd running +109 s, `Welcome to All For One 0.1 Alpha`, basic.target +401 s. Runs 2 and 3 reproduced the same sequence (menu ~+20–25 s, 0 s ~+29–33 s, kernel ~+55–68 s). Evidence: `artifacts/work/qemu-amd64/screen-grub-rebuild-*.png` (frames 017 = countdown 10 s, 027 = 0 s, 049 = kernel, 110 = systemd), `timing-grub-rebuild*.log`; countdown screenshot copied to `~/workspace/goals/all-for-one-operating-system/files/afo-amd64-grub-autoboot.png`.
- **Desktop screenshot NOT captured on this ISO:** all three boot runs were killed while the screen was in the black graphical-modeset (SDDM starting) phase — run 1 by a runtime restart, runs 2 and 3 by the host OOM killer (8 GB host, two concurrent 2 GB QEMUs plus host overhead). This is a host-resource failure, not a boot failure: every run progressed kernel → systemd → live-config → basic.target → network → graphical modeset, and the same live system already reached the Plasma desktop on the old ISO (`artifacts/work/qemu-amd64/screen-077.png`). Next requirement: re-run the boot test (2 GB/2 CPU, script `artifacts/work/qemu-amd64/boot-test-grub-rebuild3.sh`, sampler window 1500 s) when the host has memory headroom, ideally with no other QEMU running.
- **Flags:** ClamAV is NOT in this ISO — no clamav packages in the manifest or in any package list; `firewalld 2.3.1-1+deb13u1` IS present. The AFO Shield clamav manifest additions were not in the tree when this build ran and need adding before a future build. Cosmetic quirk: the GRUB menu shows `Built: 2026-12-11 02:31:46 UTC` — the preserved mtime of `splash.png` carried over from the first build via `cp -a`; the ISO itself is proven new (disk info, size, SHA, working countdown).

## Update 2026-12-12 — full wiring, rebuilt ISO, boot proof; install attempt 1 interrupted by host restart

Adrian ordered the remaining daily-driver gaps closed and the ISO recreated (2026-12-11 evening CST), lifting his earlier image-build hold for this job. AMD64 only; `build/arm64` untouched; nothing pushed to GitHub.

### What was wired into the image

All AFO content ships as AFO-original files via `build/common/includes.chroot/` (copied wholesale by live-build) plus package-list additions and chroot hooks `0200`–`0230`. No Debian package is forked, patched, rebuilt, replaced, or shadowed.

- **Brand/apps/environment** (per `docs/desktop/AFO_BRAND_AND_APPS.md`): brand design system at `/usr/share/afo/afo-brand/` with QML import path `/usr/lib/afo/qml/AFO/Brand`; Welcome/Store/Files/Settings/Security QML under `/usr/share/afo/`, compiled amd64 launcher binaries under `/usr/lib/afo/` (built against host Qt 6.4.2; image ships Qt 6.8.2 — proven live, all apps launch); `.desktop` files with Exec/Icon rewritten to installed paths; Welcome autostart (`/etc/xdg/autostart/afo-welcome.desktop`) and stock plasma-welcome kded module disabled (package not removed); hero-dark wallpaper default via wallpaper KPackages (`AFOHeroDark`/`AFOHeroLight`/`AFOSubtle`) + AFO Look-and-Feel package `org.allforone.desktop`; SDDM theme `/usr/share/sddm/themes/afo/` with `Current=afo` (live autologin kept); GRUB theme `/usr/share/grub/themes/afo/` + `GRUB_THEME` for the installed system; Plymouth theme `afo` with `quiet splash` on live and installed kernel command lines; screen-lock autolock disabled in the live image default. Package additions (all Debian trixie): `qml6-module-qtquick{,-controls,-layouts,-window}`, `qt6-svg-plugins`, `plymouth`, `snapd`, `pkexec` (required for the installer's privilege escalation and Store installs; polkitd was already present, no AFO polkit rule added — Debian's Calamares pkexec action is `auth_admin`, and Debian live-config grants the live user passwordless polkit in the live session only).
- **Security** (per `docs/development/SECURITY_WIRING.md`): `clamav`, `clamav-daemon`, `clamav-freshclam`, `clamdscan` added to `services.list.chroot` (`clamonacc` is not a package — it ships inside `clamav-daemon`); firewalld-over-nftables default-deny policy (zone `afo`, target DROP, no service port open) with `afo-firewall.service` as the single control handle; AFO Shield on-access service, freshclam signature updates every 6h, quarantine at `/var/lib/afo-shield/quarantine`; AFO values merged into Debian's `clamd.conf` by hook (not replaced); build-proxy lines scrubbed from `freshclam.conf` by hook with a fail-loud check; `afo-firewall.service`, `clamav-daemon.service`, `afo-shield-onaccess.service`, `afo-shield-freshclam.timer` enabled; Debian's `clamav-clamonacc.service`, `clamav-freshclam.service`, `clamav-freshclam-once.{timer,service}` and `nftables.service` disabled.
- **Future-proofing** (per `docs/development/FUTURE_PROOFING.md`): `unattended-upgrades` (only addition in new `afo-maintenance.list.chroot`) with AFO apt drop-ins — daily package-list update + unattended upgrade, **security origin only** (`#clear` + `origin=Debian,codename=${distro_codename}-security`), `Automatic-Reboot "false"`; tools `afo-upgrade-preflight`, `afo-hardware-report`, `afo-health` installed to `/usr/local/bin/`; `/var/lib/afo/upgrade/snapshot/` skeleton only (no snapshot helper yet).
- **Installer configuration completed**: `/etc/calamares` readable by the live user; branding descriptor completed (slideshow `show.qml` API 2, window/sidebar/navigation keys, navy/red style, shield logo — SVG logo rendering proven in the installer GUI); 15 module configs under `/etc/calamares/modules/` (unpackfs from `/run/live/medium/live/filesystem.squashfs`, GPT + 512MiB ESP + ext4/btrfs + LUKS2 options, users with Debian groups incl. sudo, root locked, autologin off by default, sddm + startplasma-wayland, services-systemd re-asserting AFO units, GRUB EFI id `all-for-one`, grubcfg timeout 5 / distributor "All For One" / `quiet splash`, live/installer package cleanup before initramfs regeneration, target cleanup stripping the live autologin line, `/etc/sudoers.d/live`, and `/etc/calamares`); Welcome "Install All For One" launches `pkexec calamares`. Offscreen smoke test in the chroot loaded settings+branding+slideshow with no FATAL before the rebuild.

### Two update lanes — how the built image honors the split

Per Adrian's direction (2026-12-11) and `docs/development/AFO_BRAND_UPDATES.md`:

- **Debian APT is the only package/app/system/environment update source.** Installed systems track codename-pinned `trixie`, `trixie-updates`, `trixie-security`. The image contains no other APT source, no AFO package repository, and no GitHub-derived package or app update mechanism. Unattended upgrades install Debian security updates only.
- **The GitHub repository (`bbbbbb12331314141414141/aio`) is the channel for AFO branding, code, and configuration updates only.** That channel was design-only in this image; it was implemented 2026-12-12 (see the branding-update section at the end of this file). The image is wired to be compatible with the split: all AFO branding/code/config lives in AFO-owned paths (`/usr/share/afo/`, `/usr/lib/afo/`, `/usr/share/afo-shield/`, `/etc/calamares/`, AFO systemd units, apt drop-ins, wallpaper/Look-and-Feel/SDDM/GRUB/Plymouth theme directories) separable from Debian-managed packages, so a future branding bundle can replace AFO files without touching Debian packages, and Debian upgrades cannot be shadowed by AFO files.
- Nothing in the image pulls apps, software, or environment updates from GitHub.

### ISO sequence (AMD64; prior ISOs preserved in `artifacts/iso-backup/`, none deleted)

| SHA-256 (prefix) | Size (B) | Packages | Notes |
|---|---|---|---|
| `08527c66…` | 2,339,069,952 | 2,021 | First desktop boot; GRUB did not auto-boot |
| `3d25347b…` | 2,518,880,256 | 2,049 | GRUB auto-boot proven ×3; desktop not seen (host OOM/contention); no ClamAV |
| `ffd832e7…` | 2,669,340,672 | 2,063 | First wired ISO; permissions/firewall/proxy/Plymouth defects found |
| `8b8893eb…` | 2,558,988,288 | 2,063 | Second wired; Plymouth crash, wallpaper, Shield engine, apt-origin defects found |
| `404663f8…` | 2,558,992,384 | 2,063 | Third wired; splash/Shield/apt fixed; wallpaper package permissions defect found |
| `68309a83…` | — | 2,063 | Fourth wired; live boot PASS incl. hero-dark wallpaper; Calamares startup defects found |
| **`b4968360…`** | **2,559,016,960** | **2,064** | **Fifth wired / current ISO** (+`pkexec`, installer config completed) |

Current ISO full SHA-256: `b49683602ed57bd15ec146cdaca519fc60f469bdf88ac6ed64967f21f34f4484`. Build log `artifacts/logs/lb-build-amd64-wired6.log`, exit 0. Manifest highlights verified: `steam-installer 1:1.0.0.83~ds-3`, `clamav`/`clamav-daemon`/`clamav-freshclam`/`clamdscan 1.4.6+dfsg-1~deb13u1`, `snapd 2.68.3-3+deb13u1+b7`, `plasma-desktop 4:6.3.6-1`, `unattended-upgrades 2.12`, `plymouth 24.004.60-5`, `pkexec 126-2`, `firewalld 2.3.1-1+deb13u1`, `calamares 3.3.14-1`, `sddm 0.21.0+git20250502.4fe234b-2`. UEFI-only layout (no MBR), same as the previously proven ISO. VLC/LibreOffice/VS Code remain Store-installable, not preinstalled (recorded wiring decision).

Defects found by boot testing and fixed in source across the wired rounds (each rebuilt and retested, no guest workarounds in proof runs): systemic 640/750 permissions on the AFO payload (fixed by source-mode normalization + fail-loud hook `0230-afo-permissions`); `afo-firewall-apply` invalid `--permanent` flag (interface had stayed in the public zone); build-proxy leak into `freshclam.conf`; missing `quiet splash`; Plymouth theme missing `[script]` header (plymouthd segfault); wallpaper default requiring Look-and-Feel package rather than seeded appletsrc; Shield engine version-parse failing without a signature database; unattended-upgrades origins appending to the stock list instead of security-only; wallpaper/LnF package directory permissions; Calamares `/etc/calamares` permissions, missing `pkexec`, incomplete branding descriptor, missing module configs, and the live-autologin line that would have copied to installed systems.

### Boot proof on the current ISO (`b4968360…`) — PASS

QEMU q35 + OVMF, TCG (no KVM in this VM), 2048 MB / 2 CPU, host uncontended, **no key press at GRUB** (2026-12-12, from QEMU start): GRUB menu +14 s (countdown 8 s shown; overlapping title text glitch at the top, cosmetic, pre-existing), countdown 0 s +22 s and auto-boot, Plymouth AFO splash +47 s (hero-dark background, gold shield "1", red progress bar, animated), AFO Welcome painted +832 s, desktop fully painted +938 s. Hero-dark wallpaper applied, panel present, stock plasma-welcome absent, `systemctl --failed` = 0 units, firewall default zone `afo`, `/usr/bin/pkexec` present. Screenshots (as-shipped, in `~/workspace/goals/all-for-one-operating-system/files/`): `afo-live-desktop.png`, `afo-live-welcome.png`, plus `afo-live-splash.png`, `afo-live-store.png`, `afo-live-files.png`, `afo-live-settings.png`, `afo-live-security.png` from the wired rounds. Evidence: `artifacts/work/qemu-amd64/timing-wired6.log`, `serial-wired6.log`, `screen-wired6-*.png`. Timings reflect TCG emulation on a shared host, not expected real-hardware performance.

### Calamares install test — attempt 1 incomplete (host restart); retries blocked by host memory

Attempt 1 on `b4968360…` (2026-12-12): launched from Welcome "Install All For One" via pkexec with no password prompt (expected live-session behaviour); GUI completed Welcome (American English) → Location (America/New_York, en_US) → Keyboard (Generic 105-key, English US) → Partitions (Erase disk, no swap, ext4, encryption off; 512 MiB FAT32 ESP + 24.5 GiB ext4 on a 25 GiB virtual disk) → Users (login `afo`, autologin off) → Summary → Install Now. Partitions created, mount job succeeded (one non-fatal warning: cannot mount `/run/systemd/resolve`), unpackfs job (11/35) ran to 8% / ~2.5 GB written after ~43 min of exec, then a host container restart killed QEMU mid-unpackfs. No Calamares error was shown; the installer had not failed. Screenshots `afo-install-01-welcome.png` … `afo-install-05-progress.png`. Installed-system boot (GRUB theme/timeout, Plymouth, SDDM login screen, desktop, cleanup of live user/packages) is therefore **not yet verified**. Retry attempt 2 (2026-12-12 11:25–12:25 UTC) never launched: host MemAvailable stayed 478–856 MB for the full 60-minute guard wait (other tenants on the shared host), below the safe floor for a 1536–1792 MB guest, so QEMU was deliberately not started. Attempt 3 (2026-12-12 12:27–13:57 UTC, extended 90-minute guard) was also blocked: MemAvailable sustained only 524–621 MB, with a brief 1884 MB spike after a container restart at ~13:47 UTC that decayed to 609 MB by the deadline — still below the 1500 MB floor, so QEMU was deliberately not launched. Prepared scripts (`boot-test-wired8.py`, `interact-wired8.py`, `memguard-wired8.py`) and guard logs (`timing-wired7.log`, `timing-wired8.log`) are in `artifacts/work/qemu-amd64/` for an immediate re-dispatch when the host frees memory, or Adrian can run the install test on his own hardware/VM with KVM, where unpackfs will take minutes rather than hours. The xz-compressed 2.39 GB squashfs makes unpackfs under TCG a multi-hour step.

### Tests (source, 2026-12-12)

`make validate` passes (22 manifests). `make test` 99 tests OK (1 skipped). Subdirectory suites run separately (known Makefile discovery gap): `tests/installation` 15/15, `tests/boot` 5/5, `tests/desktop` 5/5, `tests/security` 38 OK (1 skip), AFO Shield backend 26/26, firewall QML 9/9.

### Honest limits

- **Real-hardware testing is impossible in this VM** and has not been done. All boot/install evidence is QEMU/TCG with OVMF.
- ClamAV signature download, daemon/on-access behaviour, and EICAR quarantine are **unproven in the VM network** (guest DNS could not resolve `database.clamav.net`; daemon inactive without signatures; Shield reports this honestly). Needs a real-network test.
- Live Snap install unproven (squashfs mounts); Store shows Snap ready. Unattended-upgrades actually installing a security update unproven live. The three future-proofing tools are present and respond to `--help`; full live runs beyond that are unproven.
- SDDM AFO login screen not yet seen live (live autologin skips it); installed-system GRUB theme, Secure Boot shim chain, BIOS installs (no grub-pc — EFI-only in practice), Btrfs/swap-file/LUKS/alongside flows all unverified pending a completed install test and further runs.
- ARM64 remains paused: bootstrap+chroot complete (1,818 packages, no Steam), no ISO, no boot test. The shared wiring in `build/common` will be inherited, but AFO app launcher binaries must be rebuilt from source for ARM64 — the amd64 binaries must not be copied. Resume only on Adrian's order via `bash artifacts/run-arm64-build.sh`.
- GitHub push remains on hold at Adrian's choice; the previously delivered source zip predates the wiring and is stale — refresh it before any push. The branding-only update channel was implemented 2026-12-12 (see below).


## Branding update channel + security requirements (2026-12-12)

Adrian directed relinking the ISO's branding/assets/non-Debian-managed-apps
update source to https://github.com/bbbbbb12331314141414141/aio/all-for-one-source(1)
and added security requirements (private reporting, signed metadata/key
rotation, checksums/manifests, SBOM, Secure Boot, installer matrix,
least-privilege units/polkit, no secrets in git).

- **Updater implemented:** `afo-branding-update` (`/usr/local/bin/`) with
  config `/etc/afo/branding-update.conf` recording repo
  `https://github.com/bbbbbb12331314141414141/aio`, branch `main`, subdir
  `all-for-one-source(1)`. Check/dry-run read-only; apply requires explicit
  approval, allowlist-only AFO paths, backup + rollback, arch guard for
  amd64 binaries, nothing fetched executed, APT/Debian packages never
  touched. Repo is unsigned (HTTPS + allowlist + approval).
  Live host fetch proven: commit `4b1c970966a1baa8b2d847d47b3b20df4899c840`.
  In-guest check was NOT proven (guest reached Welcome but was
  unresponsive to input at 1536 MB under host memory starvation).
- **New ISO:** 2,559,070,208 B, SHA-256
  `823fda44bbdb26cd91423f22bfaad449822946c4633bcf3299d1381cbb0e1e9e`,
  2,064 packages (Steam, ClamAV x4, snapd, Plasma, firewalld, git, curl,
  shim-signed, grub-efi-amd64-signed verified in manifest; updater, config,
  SBOM and polkit policy verified inside squashfs). Build log
  `artifacts/logs/lb-build-amd64-branding2.log`, exit 0. Prior ISO
  preserved in `artifacts/iso-backup/`.
- **Boot proof:** QEMU OVMF Secure Boot firmware (`OVMF_CODE_4M.secboot.fd`
  + Microsoft-key vars), no key press: GRUB countdown, Plymouth, Welcome
  Center painted (~+800 s TCG). Screenshots
  `afo-branding-grub-secboot.png`, `afo-branding-welcome-secboot.png` in
  goal files. Wallpaper/panel had not painted and input was unresponsive
  at 1536 MB guest RAM with host MemAvailable ~100-400 MB, so full-desktop
  interaction in this run is NOT claimed. `bootx64.efi` in the ISO is
  byte-identical to Debian's `shimx64.efi.signed`.
- **Release integrity:** `docs/release/SHA256SUMS`, `packages.txt`
  (2,064), CycloneDX `sbom.cdx.json` (2,064 components, count-verified);
  SBOM + manifest also in-image at `/usr/share/afo/release/`.
- **Security docs:** SECURITY.md (private reporting: GitHub native
  private vulnerability reporting enabled by Adrian 2026-12-12 on
  bbbbbb12331314141414141/aio, confirmed channel; dedicated `security@`
  email optional in addition — none invented),
  `docs/security/KEY_ROTATION.md` (no custom APT repo; Debian signed
  InRelease + debian-archive-keyring is the trust root),
  `docs/security/INSTALLER_TEST_MATRIX.md` (LUKS2/Btrfs/ext4/dual-boot/
  failed-install config proof; live installs still unproven),
  `docs/security/LEAST_PRIVILEGE.md` (unit sandboxing + polkit
  auth_admin actions; systemd-analyze showed no unit syntax errors, only
  host-missing binaries).
- **Tests:** make validate pass; make test 114 OK (1 skipped);
  installation 15/15, boot 5/5, desktop 5/5, security 38 OK (1 skipped).
  Secrets scan (private-key/token patterns over source tree): no hits.
- **Still unproven:** full Calamares install + installed reboot, LUKS2/
  Btrfs/dual-boot/failed-install live runs, ClamAV signatures/daemon,
  live Snap install, in-guest branding fetch, real-hardware testing
  (impossible in this VM), ARM64 (paused, no ISO).

## Update 2026-12-12 (production run) — ARM64 ISO built; boot + install deferred on host memory; Phase D/E + license in source

- **ARM64 ISO built:** `build/arm64/live-build/all-for-one-0.1-arm64-arm64.hybrid.iso`, **4,138,543,104 B**, SHA-256 **`b68ef99297fa4bc47ecd83e46d45ae7fcb1b287bdf3a4fef87d2dc9434922583`**, **1,833 packages**, no Steam, kernel 6.12.121 arm64, Plasma 6.3.6, Calamares/ClamAV/firewalld/snapd/`shim-signed`/`grub-efi-arm64-signed`. Contents verified in squashfs: all five AFO launchers are AArch64 ELF, branding updater + config (`aio` `main`, `all-for-one-source(1)/`), release `packages.txt` + SBOM (both 1,833), polkit policy, Shield/firewall units enabled. Evidence: `artifacts/work/qemu-arm64/verification-a2-2026-12-12.md`.
- **ARM64 boot NOT proven:** the QEMU run was aborted by the host memory guard (MemAvailable 1629 → 435 MB). Boot script `artifacts/work/qemu-arm64/boot-arm64-run.py` is ready for a re-dispatch when the host has headroom. Do not claim ARM64 reaches a desktop yet.
- **AMD64 ISO unchanged:** 2,559,070,208 B, SHA-256 `823fda44bbdb26cd91423f22bfaad449822946c4633bcf3299d1381cbb0e1e9e`, 2,064 packages; QEMU UEFI + Secure Boot firmware boot to Welcome proven earlier (see above).
- **Deferred guest work (host memory, MemAvailable collapsed to ~413 MB during final integration):** full Calamares install + installed reboot, LUKS2/Btrfs/dual-boot/failed-install live runs, ARM64 boot, and live PipeWire/NetworkManager/Bluetooth verification (packages present: PipeWire 1.4.2, NetworkManager 1.52.1, bluez 5.82; inventory `artifacts/work/desktop-inventory-c-2026-12-12.md`). ClamAV live signatures/daemon and live Snap install also remain unproven. Real hardware untested.
- **Phase D (source, tested):** `afo-info` diagnostics, `afo-daemon` design + prototype core (no D-Bus binding, dry-run only), `afo-update` prototype (apply refuses), `afo-upgrade-snapshot` + backup-marker, `afo-owned-files` generator (not wired into Calamares). Forky not frozen (freeze TBA, checked 2026-12-12). 41 new tests.
- **Phase E (source, tested):** `packaging/` `afo-branding`/`afo-desktop-config`/`afo-system-config` 0.1.0~alpha.1-1 arch-all `.deb`s, reproducible, no Conflicts/Replaces, temp-root install OK; repository snapshot **unsigned by design**, signing tooling test-proven with an ephemeral key, production signing pending Adrian's offline key custody (`packaging/README.md`, `docs/security/KEY_ROTATION.md`). Maintainer email placeholder `maintainer@example.invalid`.
- **License:** Adrian chose one simple custom non-commercial license. `LICENSE.md` (copyright Adrian Michael Vickery; non-commercial use/copy/modify/share with attribution; no commercial use/sale without prior written permission; no warranty; name/trademark not granted; Debian/third-party under their own licenses), in-image copy at `build/common/includes.chroot/usr/share/afo/LICENSE.md`, README License section, `packaging/*/debian/copyright` = AFO-NonCommercial. **Current AMD64+ARM64 ISOs predate LICENSE/Phase D/E — not in the images until a rebuild.**
- **Security reporting:** GitHub native private vulnerability reporting enabled by Adrian 2026-12-12 on `bbbbbb12331314141414141/aio` (confirmed channel; `security@` optional extra only).
- **Release prep:** `docs/release/` now carries both SHA-256 lines, AMD64 + ARM64 manifests/SBOMs, `KNOWN_ISSUES.md`, `ALPHA_0.1_PREP.md`. Nothing tagged, published, pushed, or uploaded.

## Update 2026-12-13 — both ISOs rebuilt with Phase D/E wiring in-image; boot of new hashes pending

- **AMD64 ISO (rebuilt):** `build/amd64/live-build/all-for-one-0.1-amd64-amd64.hybrid.iso`, **2,559,086,592 B**, SHA-256 **`901cee900e5b50fe9665588bf7374f703aed1a16d69323a175b82e25db3b7c9d`**, **2,064 packages** (package list identical to `docs/release/packages.txt`, diff empty). Build log `artifacts/logs/lb-build-amd64-rebuild2.log`, exit 0. Steam present; shim/GRUB signed.
- **ARM64 ISO (rebuilt):** `build/arm64/live-build/all-for-one-0.1-arm64-arm64.hybrid.iso`, **4,138,563,584 B**, SHA-256 **`10f4111bdbbd4983a0b31d0910062f4bc1be87303bd7997c1e603d5ad6449eb4`**, **1,833 packages** (package list identical to `docs/release/packages-arm64.txt`). Build log `artifacts/logs/lb-build-arm64-rebuild4.log` SUCCESS (rebuild2/3 interrupted by runtime restarts). No Steam; AArch64 launchers; shim/grub-efi-arm64 signed. In-image ARM64 release files regenerated by the runner (`packages.txt` 56,696 B, SBOM 526,729 B, 1,833 components).
- **Contents verified in squashfs (both arches, coordinator):** LICENSE/SECURITY, `afo-update`/`afo-owned-files`/`afo-upgrade-snapshot`/`afo-branding-update`/`afo-info`, `afo-daemon` shipped **disabled** (prototype: no D-Bus binding, no `afo-daemon` user yet), both polkit policies, branding config (`aio`, `main`, `all-for-one-source(1)/`), release manifest+SBOM, Shield/firewall. Phase D/E production wiring is now in-image; the Phase E `afo-*` `.deb`s are not installed packages (package lists unchanged) and the unsigned repo snapshot is not in the images.
- **Boot status:** boot tests for these new hashes are **not yet done**. Prior AMD64 boot proof was `823fda44…`; ARM64 boot is still unproven. Do not claim new-ISO boot.
- **Prior ISOs preserved:** `artifacts/iso-backup/*823fda44*` and `*b68ef992*`.
- **Release metadata regenerated:** `docs/release/SHA256SUMS` (both new hashes), `packages.txt`/`packages-arm64.txt` from the actual `.packages` files, `sbom.cdx.json` (2,064) / `sbom-arm64.cdx.json` (1,833) via `scripts/generate-sbom.py`, count-verified. Source copy at `build/common/includes.chroot/usr/share/afo/release/` synced to the AMD64 docs versions for the next build/commit (in-image copies already match package counts).
- **Tests:** wiring worker reported `make validate` OK (23 manifests), `make test` 174 OK, security 38/1 skip, installation 15, boot 5, desktop 5. Re-run during release finalization 2026-12-13: `make validate` OK (23 manifests), `make test` 174 OK.
- **Remaining blockers:** boot of both rebuilt ISOs, full Calamares install + installed reboot, LUKS2/Btrfs/ext4/dual-boot/failed-install live flows, ClamAV signatures/daemon live, Snap live install, PipeWire/NetworkManager/Bluetooth live, real-hardware testing, unsigned branding channel + unsigned AFO package repo (signing pending Adrian's offline key custody), maintainer placeholder `maintainer@example.invalid`. Nothing tagged/published/pushed/uploaded.

## Update 2026-12-13 — VirtualBox: AMD64 boot-proven in EFI mode; ISO is UEFI-only

- Adrian reported "the amd iso is not bootable" / VirtualBox "no bootable
  media found", then enabled EFI in VirtualBox and reported it "seems to
  function just fine", and confirmed he reached the live desktop. So
  AMD64 `901cee90…` is **boot-to-live-desktop proven in VirtualBox EFI**
  (installer result recorded in the next update below).
- Root cause: both ISOs are **UEFI-only by design** (`--bootloaders
  grub-efi`; El Torito catalog has exactly one UEFI image,
  `/boot/grub/efi.img`, no BIOS/isolinux image, no MBR system area —
  verified statically with xorriso on `901cee90…`, prior `823fda44…`,
  and ARM64 `10f4111b…`). VirtualBox defaults to legacy BIOS, hence
  "no bootable media found". Fix for testers: Settings → System →
  Motherboard → **Enable EFI (special OSes only)**. Secure Boot is not
  a VirtualBox default and is not required. Documented in
  `docs/release/KNOWN_ISSUES.md`.
- ARM64 static check: UEFI El Torito image present (3,571,712 B
  efi.img), grub.cfg/kernel 6.12.121 arm64/initrd/squashfs present;
  boot itself still unproven.
- **BIOS+UEFI hybrid enhancement prepared in source, NOT shipped:**
  amd64 `auto/config` now `--bootloaders "syslinux,grub-efi"`
  (lb config accepts it: LB_BOOTLOADER_BIOS=syslinux,
  LB_BOOTLOADER_EFI=grub-efi), `isolinux`+`syslinux-common` added to
  amd64 package list, isolinux auto-boot timeout override
  (`build/common/bootloaders/isolinux/isolinux.cfg`, timeout 100)
  staged by prepare-live-build.sh (amd64 only), regression test added.
  Current ISOs do NOT contain this. Ship only after a rebuild Adrian
  approves + SeaBIOS and OVMF boot tests of the new hash.

## Update 2026-12-13 — AMD64 full install + installed reboot proven (Adrian, VirtualBox EFI)

- Adrian confirmed the installer **completed and rebooted into the
  installed system** on AMD64 ISO `901cee90…` in VirtualBox with EFI
  enabled, after reaching the live desktop. This is the first
  completed Calamares install + installed-system reboot evidence;
  earlier QEMU attempts were blocked by host memory (attempt 1
  interrupted at unpackfs 8%).
- Not reported, therefore not claimed: filesystem choice (ext4 vs
  Btrfs), encryption/LUKS2 use, partitioning layout, SDDM
  login-screen specifics, installed GRUB theme rendering, and
  post-install update behaviour.
- Still open: ARM64 boot and install; LUKS2, Btrfs, dual-boot and
  failed-install live matrix; real-hardware testing.
