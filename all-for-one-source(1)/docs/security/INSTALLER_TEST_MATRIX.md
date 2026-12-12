# Installer test matrix

Calamares flows, config source, and exact proof level. Live full installs
in the build VM are host-memory-blocked (see MILESTONE_2_STATUS.md); a flow
is only "live-proven" when an install + reboot actually completed.

| Flow | Config | Config/test proof | Live proof |
|---|---|---|---|
| ext4 erase-disk | `partition.conf`: GPT, `defaultFileSystemType: ext4` | tests/installation + tests/test_security_requirements.py | GUI/partition/mount/unpackfs 8% proven 2026-12-12; completion + installed reboot NOT proven (host restart/memory) |
| Btrfs root | `availableFileSystemTypes: [ext4, btrfs]`, `mount.conf` subvolumes `@`, `@home`, `@swap` | config tests assert subvolume layout | NOT live-proven |
| LUKS2 encrypted | `enableLuksAutomatedPartitioning: true`, `luksGeneration: luks2` | config tests assert LUKS2 automated partitioning | NOT live-proven |
| Dual-boot / alongside | Calamares alongside choice with GPT + 512MiB ESP (`efi` block); `initialPartitioningChoice: none` forces an explicit choice | config tests assert ESP + no silent default | NOT live-proven; no second OS present in test VM |
| Failed install / rollback | Calamares aborts before bootloader on module failure; target cleanup modules (`packages-*-cleanup`, `shellprocess-targetcleanup`) strip live-only state | config tests assert cleanup modules present in settings sequence | NOT live-proven; next test: kill power mid-unpackfs on a VM with KVM and confirm the disk is left unbootable-but-recoverable and a retry install succeeds |

Next live tests (need KVM/real hardware or a host with sustained free RAM):
complete ext4 install + reboot; Btrfs install + reboot + subvolume check;
LUKS2 install + passphrase unlock at boot; alongside install next to an
existing OS; interrupted install + retry. Record each result here with
date and image hash before claiming it.
