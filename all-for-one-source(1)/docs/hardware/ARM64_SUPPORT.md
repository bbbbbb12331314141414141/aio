# ARM64 support policy

ARM64 is a first-class AFO architecture, but ARM64 hardware is not uniform.
Support is claimed per profile, never for ARM64 in general.

Initial targets:

1. QEMU `virt` with AArch64 UEFI firmware
2. A named UEFI reference platform
3. A Raspberry Pi-class development target
4. Additional boards only after boot, display, networking, storage, and
   installer tests are recorded

Each profile documents firmware, device tree or ACPI requirements, kernel
package, graphics driver, wireless firmware, storage controller, installer
path, and known limitations.
