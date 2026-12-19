# Changed files — dbus machine-id fix (2026-12-19)

Adrian was right: dbus.service failed on the installed system.
Root cause: /etc/machine-id shipped 0660 root:root, dbus-daemon
(messagebus) could not read it. Fix: 0230 hook chmod 0644 +
/var/lib/dbus/machine-id symlink; afo-target-verify re-asserts
on target. New AMD64 ISO bacd1700...fccf (2,969,567,232 B,
2,077 packages, kernel 6.12.122; note both 6.12.121+122 kernels
in image). Tests 175 OK + desktop 15 OK. QEMU UEFI boot to
Plymouth splash. Not uploaded.
