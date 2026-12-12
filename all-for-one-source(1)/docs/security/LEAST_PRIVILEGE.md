# Least-privilege units and polkit rules

## systemd units (audited 2026-12-12)

| Unit | Runs as | Why root (if root) | Sandboxing applied |
|---|---|---|---|
| `afo-firewall.service` | root | systemctl + firewall-cmd/nft netlink | NoNewPrivileges, PrivateTmp, ProtectHome/Hostname/Clock/KernelLogs, RestrictSUIDSGID, LockPersonality, MemoryDenyWriteExecute, CapabilityBoundingSet=CAP_NET_ADMIN CAP_SYS_ADMIN |
| `afo-shield-freshclam.service` | root -> drops to clamav | freshclam privilege drop + clamd reload | ProtectSystem=strict, ReadWritePaths=/var/lib/clamav /var/log/clamav, PrivateTmp, ProtectHome, CapabilityBoundingSet=CAP_SETUID CAP_SETGID CAP_CHOWN CAP_DAC_OVERRIDE |
| `afo-shield-onaccess.service` | root | fanotify permission events need CAP_SYS_ADMIN | ProtectSystem=strict, ProtectHome=read-only (scans /home), ReadWritePaths=/var/lib/afo-shield /var/log/clamav, CapabilityBoundingSet=CAP_SYS_ADMIN CAP_DAC_OVERRIDE CAP_CHOWN |
| `afo-shield-freshclam.timer` | n/a | timer only | n/a |
| branding update | no unit | check/dry-run are manual and read-only; apply is manual + approved. No auto-apply timer exists by design | tool-level allowlist/backup/rollback |

Debian's own units (clamav-daemon, firewalld, sddm, apt timers) are not
modified; AFO only enables/disables them.

## polkit

`/usr/share/polkit-1/actions/org.allforone.policy` defines least-privilege
actions for AFO privileged helpers — branding-update apply, firewall
apply, Shield prevention admin — all `auth_admin` / `auth_admin_keep`,
never `yes` for unprivileged or inactive sessions. Debian-managed actions
(apt, snap, flatpak, Calamares) keep Debian's shipped policies; AFO does
not redefine or loosen them. Live-session passwordless behaviour, where
present, is Debian live-config's, not an AFO rule.
