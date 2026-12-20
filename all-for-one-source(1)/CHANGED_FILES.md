# Changed files — install-verify fix + Discover out + tools/Flathub/ClamAV boot (2026-12-19)

Adrian's VMware install of bacd1700 failed in afo-target-verify:
runuser to messagebus (shell /usr/sbin/nologin) can never execute
test — false positive, install failed. Fix: repair perms first,
verify machine-id by mode bits, pwck warning-only.
Also: plasma-discover removed+pinned+purged (AFO Store is the
store); LibreOffice/VLC/Ghostwriter preinstalled (Ark/Okular/
Spectacle already; VS Code Flatpak via Store, not in Debian);
Flathub system remote preconfigured; ClamAV silent at startup
(freshclam at boot -> signatures -> clamd + on-access; no Shield
GUI autostart; first boot needs network for signatures).
New AMD64 ISO b84b8c5c...22a4 (3,268,362,240 B, 2,332 packages).
Tests 175 OK + installation/desktop 36 OK, validate OK.
QEMU unavailable on this host; install/login/desktop unproven.
Not uploaded.
