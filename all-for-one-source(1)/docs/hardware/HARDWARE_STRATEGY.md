# All For One — Hardware Strategy

Status: Pillar 2 of the AFO future-proofing work (2026-12-11).
Scope: Debian 13 "Trixie", KDE Plasma 6 / Wayland, AMD64 + ARM64 first-class,
live-build images, Calamares installer.

## Binding policy

Debian maintains the kernel, base system, KDE Plasma, drivers, firmware
packaging, applications, and security updates. AFO does **not** fork, patch,
rebuild, replace, or shadow Debian packages. AFO maintains only AFO-original
components and configuration. Every package named in this document was
verified against Debian trixie on 2026-12-11 (see
"Package verification" at the end). Nothing in this document is a promise
that a given piece of hardware works; support is claimed per device class
and, on ARM64, per hardware profile (see `ARM64_SUPPORT.md`).

## 1. Kernel and firmware strategy

### Kernel

AFO ships the Debian kernel metapackages, so the kernel tracks Debian
stable and security updates with no AFO involvement:

| Architecture | Metapackage | Version in trixie (2026-12-11) |
| --- | --- | --- |
| AMD64 | `linux-image-amd64` | 6.12.121-1 (Linux 6.12 LTS) |
| ARM64 | `linux-image-arm64` | 6.12.121-1 (Linux 6.12 LTS) |

Kernel updates arrive through the normal Debian stable + security
channels. AFO never carries a custom kernel, a kernel patch set, or a
kernel built outside Debian. If a device needs a newer kernel than trixie
ships, the answer is the backports policy in section 2 — not a local
kernel build.

### Firmware packages (non-free-firmware)

The live-build configuration for both architectures already enables the
archive areas `main contrib non-free-firmware`. Firmware comes from
Debian's `non-free-firmware` component only. The image manifests already
include the baseline set below; the rest of this section is the
reference list for adding a device class (section 3).

Baseline firmware already in the image manifests
(`firmware-atheros`, `firmware-brcm80211`, `firmware-iwlwifi`,
`firmware-linux`, `firmware-misc-nonfree`, `firmware-realtek`):

| Package | Contents | Verified in trixie |
| --- | --- | --- |
| `firmware-linux` | Metapackage pulling in `firmware-linux-free` + `firmware-linux-nonfree` | yes |
| `firmware-linux-nonfree` | Metapackage, version 20250410-2; depends on `firmware-amd-graphics` and `firmware-misc-nonfree`; recommends `amd64-microcode` and `intel-microcode` | yes |
| `firmware-linux-free` | Free firmware for various drivers | yes |
| `firmware-amd-graphics` | Binary firmware for AMD/ATI graphics and NPU chips | yes |
| `firmware-intel-graphics` | Binary firmware for Intel graphics | yes |
| `firmware-nvidia-graphics` | Binary firmware for NVIDIA graphics | yes |
| `firmware-misc-nonfree` | Binary firmware for various drivers in the kernel | yes |
| `firmware-iwlwifi` | Binary firmware for Intel wireless cards (iwlwifi), 20250410-2 | yes |
| `firmware-realtek` | Binary firmware for Realtek wired/wireless/Bluetooth devices | yes |
| `firmware-atheros` | Binary firmware for Atheros/Qualcomm wireless cards | yes |
| `firmware-brcm80211` | Binary firmware for Broadcom/Cypress 802.11 wireless cards | yes |
| `firmware-mediatek` | Binary firmware for MediaTek wireless/Bluetooth devices | yes |
| `firmware-qcom-soc` | Binary firmware for Qualcomm SoCs | yes |
| `firmware-sof-signed` | Signed firmware for Intel Sound Open Firmware (audio DSPs) | yes |
| `intel-microcode` | Processor microcode firmware for Intel CPUs | yes |
| `amd64-microcode` | Platform firmware and microcode for AMD CPUs and SoCs | yes |
| `raspi-firmware` | Raspberry Pi GPU firmware and bootloaders (models 0–4 families), 1.20240424+ds-6; suggests `bluez-firmware` and `firmware-brcm80211` | yes |
| `bluez-firmware` | Firmware for Bluetooth devices (suggested by `raspi-firmware`) | yes |

Rules:

- Firmware is installed as a Debian package from `non-free-firmware`,
  never by downloading a vendor blob into `/lib/firmware` by hand and
  never by copying firmware out of another distribution's package.
- Microcode (`intel-microcode`, `amd64-microcode`) is installed via the
  Debian packages so it is updated with the system; it is not loaded
  from a hand-placed file.
- `raspi-firmware` covers the Raspberry Pi-class target's boot firmware.
  It does not by itself make a Pi a supported AFO target — that still
  needs a recorded hardware profile (section 4).
- Firmware that Debian does not package is **not** shipped. See
  section 3 for what happens then.

### Device firmware updates (fwupd / LVFS)

Device firmware (UEFI capsule updates, SSDs, docks, peripherals) is
handled by `fwupd` from Debian main, using the Linux Vendor Firmware
Service (LVFS) as the upstream source. `fwupd` is already in the image
manifests (`services.list.chroot`).

| Package | Purpose | Verified in trixie |
| --- | --- | --- |
| `fwupd` | Firmware update daemon and `fwupdmgr` CLI | yes |
| `fwupd-amd64-signed` | Signed `fwupd` binary for AMD64 systems with UEFI Secure Boot | yes |
| `fwupd-arm64-signed` | Signed `fwupd` binary for ARM64 systems with UEFI Secure Boot | yes |

Rules:

- Firmware updates are offered, never forced: the user (or the AFO
  update flow) runs `fwupdmgr` explicitly. A failed or interrupted
  device-firmware update can brick a device, so AFO never applies one
  silently during install or unattended update.
- On Secure Boot systems the signed variant for the architecture must
  be present; the unsigned daemon alone cannot apply capsule updates
  there.
- LVFS coverage is per vendor and per device. "fwupd is installed"
  does not mean "this device gets firmware updates" — `fwupdmgr
  get-devices` is the source of truth, and
  `system/afo-hardware/afo-hardware-report` reports exactly that (or
  honestly reports that fwupd is unavailable).
- AFO does not run its own firmware server and does not mirror LVFS.

## 2. Backports policy

**AFO does not use `trixie-backports` by default.** The image ships no
backports APT source, no backports-pinned package, and no backports
kernel. Rationale:

- Backports are rebuilt from Debian testing for stable. They are
  maintained on a best-effort basis and are **not security-supported
  like stable**: backports do not get Debian Security Advisories, and
  security fixes arrive when a maintainer rebuilds the package, not on
  the stable security timeline. Shipping them by default would quietly
  downgrade the security posture of the whole image for every user.
- AFO's promise is a stable Debian base. Pulling newer kernels, Mesa,
  or firmware from backports by default would trade that stability for
  hardware coverage AFO has not tested.
- Backports packages are pinned at low priority and never install
  implicitly, so enabling the suite "just in case" still invites
  drift: one `-t trixie-backports` install can pull a newer kernel or
  firmware stack that then has to be carried, tested, and explained.

**When backports are allowed — narrow, recorded, per-package:**

1. A specific device class cannot work at all on the trixie kernel or
   firmware, and a backported kernel (`linux-image-amd64` /
   `linux-image-arm64` from `trixie-backports`) or firmware package
   demonstrably enables it.
2. The decision is recorded in the device-class enablement note
   (section 3) or the ARM64 hardware profile (section 4): which
   package, which version, why stable is insufficient, and what the
   rollback is (remove the backports package; stable remains installed
   alongside for the kernel).
3. Only the named package is installed, with an explicit target
   (`apt install -t trixie-backports <package>` or
   `<package>/trixie-backports`). The backports suite is never given
   default priority and never used for a system-wide upgrade.
4. The backports package is re-evaluated at every Debian point
   release: if stable has caught up, the backports package is dropped.
   At the Debian 14 (Forky) transition, all backports use is reviewed
   from scratch — backports do not carry across a release upgrade
   automatically.

What backports are never used for: shipping a newer desktop, newer
applications, or a newer toolchain "because it is newer"; papering over
a missing Debian driver (section 3); or supporting hardware that
Debian's kernel does not support at all.

## 3. Device enablement flow

Use this flow for every new device class: Wi-Fi, GPU, printers,
Bluetooth, audio DSPs, storage controllers, and anything else. Work
the steps in order and record the outcome; do not skip to "install
the vendor driver".

### Step 1 — Detect

Run `system/afo-hardware/afo-hardware-report` (text or `--json`). It
reports architecture, kernel, CPU, GPU (from `lspci`), network devices,
firmware status from `fwupdmgr` if present, and missing-firmware hints
from the kernel log. For anything the report cannot see, use `lspci`
and `lsusb` and note the PCI/USB IDs — IDs, not marketing names, are
what map to a driver.

### Step 2 — Map to a Debian driver/firmware package

Find the in-kernel driver for the PCI/USB ID and the Debian firmware
package it needs, using the table in section 1 and
`packages.debian.org` for trixie. The driver must be in the Debian
kernel package; the firmware must be in a Debian package (usually
`non-free-firmware`). Examples of the mapping:

| Device class | Driver source | Typical Debian firmware package |
| --- | --- | --- |
| Intel Wi-Fi | in-kernel `iwlwifi` | `firmware-iwlwifi` |
| Realtek Wi-Fi / Ethernet / Bluetooth | in-kernel `rtw88`/`r8169`/`btusb` | `firmware-realtek` |
| Broadcom Wi-Fi (incl. Raspberry Pi) | in-kernel `brcmfmac` | `firmware-brcm80211` |
| Atheros/Qualcomm Wi-Fi | in-kernel `ath10k`/`ath11k` | `firmware-atheros` |
| AMD GPU | in-kernel `amdgpu` | `firmware-amd-graphics` |
| Intel GPU | in-kernel `i915`/`xe` | `firmware-intel-graphics` |
| NVIDIA GPU | in-kernel `nouveau` (open driver) | `firmware-nvidia-graphics` |
| Intel audio DSP | in-kernel SOF | `firmware-sof-signed` |
| Printers | CUPS + driver packages | `cups`, `printer-driver-gutenprint`, `printer-driver-hpcups`, `printer-driver-all` |
| Bluetooth | in-kernel `btusb` + BlueZ | `bluez`, `bluez-firmware` |

Notes:

- For NVIDIA, the Debian kernel's open `nouveau` driver is what
  trixie supports in the kernel. The proprietary NVIDIA driver is a
  separate Debian packaging question (`non-free` component, DKMS) and
  is **not** part of this strategy; it is not shipped in the image and
  no decision to support it has been made.
- Printer support is CUPS plus Debian driver packages. A printer whose
  only driver is a vendor binary with no Debian package is
  unsupported (see below).
- `mesa-vulkan-drivers` (Debian main) is the Vulkan driver package for
  supported GPUs; it is a Debian package, not a vendor download.

### Step 3 — Verification checklist

Record all of these before the device class is called supported:

- [ ] Device appears in `lspci`/`lsusb` with the expected IDs.
- [ ] The kernel driver is bound (check `/sys/bus/pci/devices/<id>/driver`
      or `lspci -k`).
- [ ] No "Direct firmware load failed" / missing-firmware lines for
      the device in the kernel log after boot.
- [ ] Functional test passes: Wi-Fi associates and passes traffic;
      GPU renders (Plasma session starts, `glxinfo`/`vulkaninfo`
      shows the device); printer prints a test page; Bluetooth pairs
      and connects; audio plays through the DSP.
- [ ] Result survives a reboot (firmware is in the initramfs where
      needed; nothing depends on a manually copied file).
- [ ] On ARM64, the result is recorded in the board's hardware
      profile (section 4). On AMD64, in the device-class note.
- [ ] `afo-hardware-report` output for the machine is attached to the
      record.

### Step 4 — When no Debian driver exists

Be honest. If the device has no in-kernel driver in Debian's trixie
kernel and no Debian firmware package, AFO does **not** support it, and
none of the following are done:

- No out-of-tree kernel module is built, shipped, or DKMS-wrapped for
  the image. Out-of-tree modules break the binding policy (Debian
  maintains the kernel) and become unmaintained the moment the kernel
  updates.
- No vendor binary blob is downloaded at install time or copied into
  `/lib/firmware` by a script.
- No third-party repository is added to APT sources.
- No promise is made that a future AFO release will support it.

What *is* done: the device is recorded as unsupported with its
PCI/USB IDs, the upstream state (driver in a newer kernel? in
development? vendor-only?), and the re-check trigger (a Debian kernel
or firmware update, a new Debian release, or the Forky transition).
Where a driver exists upstream but not yet in Debian, the correct path
is an upstream contribution or a Debian bug report — not a local fork.
A user who needs the device today is told plainly to use hardware
Debian supports, or to wait for the recorded re-check.

## 4. ARM64 hardware profiles

ARM64 support is per profile, never general (`ARM64_SUPPORT.md`).
Initial targets: QEMU `virt` (AArch64 UEFI), a named UEFI reference
platform, a Raspberry Pi-class target; additional boards only after
recorded boot, display, networking, storage, and installer tests.

### Profile template

Each profile is a document under `docs/hardware/profiles/` named for
the board/platform (for example `qemu-virt.md`, `<board>.md`). A
profile records:

- Board/platform name, SoC, and revision; the exact firmware or
  bootloader used (UEFI EDK2 build, U-Boot version, or
  `raspi-firmware` version) and where it came from (Debian package
  name where applicable).
- Device tree or ACPI requirement: which DTB, whether it ships in
  the Debian kernel package, and what happens if it does not.
- Kernel package (`linux-image-arm64` version) and any kernel
  command-line additions.
- Graphics driver and firmware (`firmware-amd-graphics`,
  `firmware-intel-graphics`, or the SoC GPU driver and its firmware
  package, if any; "none — serial/headless" where that is the truth).
- Wireless firmware package, if the board has wireless
  (`firmware-brcm80211` for Raspberry Pi-class boards, etc.).
- Storage controller and boot path (NVMe, eMMC, SD, USB).
- Installer path: whether Calamares completes on the board, and any
  board-specific installer step.
- Test record: date, image build, and results for boot, display,
  networking, storage, and installer — each pass/fail with evidence
  (`afo-hardware-report` output attached).
- Known limitations, stated plainly (for example: "no GPU
  acceleration", "Wi-Fi works, Bluetooth untested").

A profile with empty test fields is a *proposal*, not support. A board
is supported only when its profile has passing boot, display,
networking, storage, and installer tests recorded against a real
image.

### Keeping profiles current

- **Review cadence:** every profile is re-checked at each Debian
  point release, and immediately when a kernel or firmware update
  touches `linux-image-arm64`, `firmware-linux-nonfree`, or a
  firmware package the profile names. A profile whose tests predate
  the current point release is marked stale until re-tested.
- **Change trigger:** any change to a profile's firmware, DTB, kernel
  package, or installer path requires a fresh boot test on the real
  board (or QEMU `virt` for that profile) before the profile is
  updated.
- **Deprecation:** if a board's firmware or DTB stops being available
  from Debian, or its tests fail across two consecutive point
  releases with no Debian-side fix, the profile is marked deprecated
  with the reason and the last known-good image version — not
  silently deleted, and not kept as if it still worked.

## 5. Architecture roadmap

### What AFO supports today

AMD64 and ARM64, first-class, from Debian 13 trixie. Nothing else is
supported, and nothing in this section claims otherwise.

### riscv64 — the plausible next architecture

Debian 13 trixie officially supports riscv64 for the first time
(64-bit RISC-V, RV64GC target, UEFI-based booting as the default).
The Debian kernel metapackage `linux-image-riscv64` exists in trixie
(version 6.12.121-1, same 6.12 LTS series as the other architectures),
and Debian's trixie release notes list riscv64 among the supported
architectures alongside amd64, arm64, armhf, ppc64el, and s390x.
Supported trixie riscv64 hardware includes SiFive HiFive Unmatched,
Microchip PolarFire, and VisionFive 2 / JH7110 platforms, plus QEMU
emulation.

That is a Debian fact, not an AFO commitment. Adding riscv64 to AFO
would require all of the following, in order, and none of it has been
started:

1. **Debian port status confirmed at the time of the work** —
   riscv64 is official in trixie, but AFO must confirm the port's
   installer support, build coverage, and LTS-term architecture set
   (the supported-architecture set shrinks during the LTS term) before
   committing.
2. **live-build support** — a riscv64 live-build tree mirroring the
   amd64/arm64 trees: `--architecture riscv64`, `--distribution
   trixie`, riscv64 package lists, and a bootloader configuration
   (UEFI via GRUB, matching Debian's riscv64 UEFI default). Live-build
   must actually produce a bootable riscv64 image; that has not been
   attempted.
3. **Kernel** — `linux-image-riscv64` from Debian, tracked the same
   way as the other architectures. No custom kernel.
4. **Installer** — Calamares must run and complete on riscv64
   (QEMU `virt` riscv64 first, then a named real board). Installer
   support is a gate, not an afterthought.
5. **Hardware profile** — at least one named riscv64 reference
   platform with a profile following section 4 (QEMU `virt` riscv64
   plus one real board), with boot, display, networking, storage, and
   installer tests recorded.
6. **Testing** — QEMU riscv64 boot test of the built image, then
   real-hardware tests. No riscv64 image is released without both.
7. **Release decision** — riscv64 becomes a supported AFO
   architecture only when 1–6 are done and recorded. Until then it is
   "under evaluation", not "supported".

Other Debian architectures (`ppc64el`, `s390x`, `armhf` as a primary
target) are out of scope for AFO: there is no desktop use case, no
live-build or installer work planned, and no profile for them. If that
changes, the same seven steps apply.

### Debian 14 (Forky)

Debian 14 "Forky" is currently testing. AFO stays on trixie until a
deliberate migration decision is made; there is no automatic move to
testing. At the Forky transition, this strategy is revisited in full:
kernel series, firmware package set, backports usage (section 2),
ARM64 profile re-testing, and whether riscv64 work (above) is worth
starting. Trixie regular support ends 2028-08-09 and LTS ends
2030-06-30, so the migration decision must be made well before the
regular-support date — but it is a decision, not a deadline in this
document.

## Package verification

Verified 2026-12-11. Method: `packages.debian.org/trixie/<package>`
for `firmware-linux-nonfree`, `firmware-iwlwifi`, `linux-image-amd64`,
`linux-image-arm64`, `linux-image-riscv64`, `fwupd-arm64-signed`, and
`raspi-firmware`; plus the trixie amd64 `main` and `non-free-firmware`
apt package lists fetched by the AMD64 live-build run (Debian's own
lists, cached under `build/amd64/live-build/cache/bootstrap/`), which
confirm the remaining names: `firmware-linux`, `firmware-linux-free`,
`firmware-amd-graphics`, `firmware-intel-graphics`,
`firmware-nvidia-graphics`, `firmware-misc-nonfree`,
`firmware-realtek`, `firmware-atheros`, `firmware-brcm80211`,
`firmware-mediatek`, `firmware-qcom-soc`, `firmware-sof-signed`,
`intel-microcode`, `amd64-microcode`, `fwupd`, `fwupd-amd64-signed`,
`bluez`, `bluez-firmware`, `cups`, `printer-driver-gutenprint`,
`printer-driver-hpcups`, `printer-driver-all`, and
`mesa-vulkan-drivers`. No Ubuntu apt data was used. Versions quoted
are those live on 2026-12-11 and will move with Debian point releases
and security updates; package *names* are the stable contract.

## Open risks and limits

- Firmware coverage is Debian's, not AFO's: a device whose firmware
  Debian does not package is unsupported, and that will disappoint
  users with newer Wi-Fi or GPU hardware.
- The trixie kernel (6.12 LTS) will age. New hardware released after
  trixie will often need a newer kernel or firmware than stable
  provides; the backports policy (section 2) is deliberately narrow,
  so some such hardware will simply be unsupported until Forky.
- fwupd/LVFS coverage depends on vendors. Many devices, especially on
  ARM64 boards, will report no updatable devices; that is expected,
  not a bug.
- ARM64 profiles are only as good as their last test. A profile
  marked current today can go stale at the next point release.
- This document names no riscv64 support. Any riscv64 claim before
  the section 5 checklist is complete would be false.
