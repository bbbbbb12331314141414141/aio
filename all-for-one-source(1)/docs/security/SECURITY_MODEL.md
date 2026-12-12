# AFO security model

Debian maintains security updates for Debian packages. AFO systems receive
them directly from Debian security repositories; AFO does not delay, rebuild,
or replace those packages.

AFO is responsible for secure defaults and AFO-original code:

- UEFI Secure Boot through Debian shim/GRUB/kernel signing initially
- LUKS2 installer option
- firewalld/nftables enabled by default
- signed metadata for the AFO-original package repository
- polkit mediation and least-privilege systemd services
- Flatpak sandboxing where suitable
- no secrets in Git, CI logs, or release artifacts
- documented vulnerability, key-rotation, and revocation processes
