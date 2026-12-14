# Changed files — black-screen fix audit + AMD64 rebuild

- `build/common/includes.chroot/etc/sddm.conf.d/10-afo.conf`
- `build/common/includes.chroot/etc/systemd/system/afo-shield-onaccess.service`
- `system/security/antivirus/systemd/afo-shield-onaccess.service`
- `build/common/includes.chroot/etc/systemd/system/afo-shield-freshclam.service`
- `system/security/antivirus/systemd/afo-shield-freshclam.service`
- `tests/desktop/test_sddm_greeter.py`
- `tests/installation/test_calamares_config.py`
- `docs/release/KNOWN_ISSUES.md`
- `docs/release/SHA256SUMS`
- `docs/release/packages.txt`
- `docs/release/sbom.cdx.json`
- `ROADMAP.md`
- `build/common/includes.chroot/etc/default/grub.d/afo-graphics.cfg`
- `build/common/includes.chroot/etc/grub.d/41_afo_safe_graphics`
- `build/common/hooks/live/0230-afo-permissions.hook.chroot`
- `build/common/includes.chroot/etc/calamares/modules/displaymanager.conf`
- `build/common/includes.chroot/usr/libexec/afo-target-verify`
- `build/common/includes.chroot/etc/calamares/modules/shellprocess-targetcleanup.conf`
- `build/common/includes.chroot/usr/share/afo/release/packages.txt`
- `build/common/includes.chroot/usr/share/afo/release/sbom.cdx.json`

Suggested commit message: Fix installed black screen/login loop: X11 greeter+session, target account verify, safe graphics

New AMD64 ISO SHA-256 741bd2672efe51d4686ca8e765928ad3b883e3ceb441908aeb74bd3542510c65 (2,671,247,360 B, 2,066 packages). ARM64 ISO predates fix.
