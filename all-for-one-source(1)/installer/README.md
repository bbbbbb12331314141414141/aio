# AFO installer

Calamares, maintained by Debian as a package, is the initial live installer.
AFO supplies configuration and branding in this directory.

Required Alpha installer flows:

- language, locale, keyboard, and timezone
- erase disk, alongside where safe, and manual partitioning
- ext4 default and Btrfs option
- optional LUKS2 encryption
- user creation and hostname
- UEFI bootloader installation
- removal of live-only configuration
- install logs and honest failure reporting

The configuration in `calamares/` is a scaffold until it passes QEMU
install/reboot tests on AMD64 and ARM64.
