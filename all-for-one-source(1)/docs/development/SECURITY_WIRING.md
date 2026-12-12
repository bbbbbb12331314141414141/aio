# AFO Security wiring — firewall + AFO Shield (ClamAV)

Consolidated wiring checklist for the next image build. Nothing in this
document has been applied to any image: the firewall and antivirus work
was built and tested in source only, while image builds were running.
No package manifest was edited.

## 1. Package manifest additions

### Firewall — none needed

`firewalld` (2.3.1-1+deb13u1) and `nftables` (1.1.3-1) are already in
`build/common/packages/services.list.chroot`. Re-check both names are
still there at build time; do **not** add `ufw`.

### Antivirus — add four packages

Add to `build/common/packages/services.list.chroot`:

| Package | Trixie version | Provides |
|---|---|---|
| `clamav` | 1.4.6+dfsg-1~deb13u1 | `clamscan` |
| `clamav-daemon` | 1.4.6+dfsg-1~deb13u1 | `clamd`, `clamonacc`, `clamav-daemon.service`, `clamav-clamonacc.service` |
| `clamav-freshclam` | 1.4.6+dfsg-1~deb13u1 | `freshclam` |
| `clamdscan` | 1.4.6+dfsg-1~deb13u1 | `clamdscan` |

Do **not** add a package named `clamonacc` — it is not a package; the
binary ships inside `clamav-daemon`. All four exist for amd64 and arm64.

## 2. Files to install into the image

### Firewall (from `system/security/firewall/`)

| Source | Destination |
|---|---|
| `afo.nft` | `/etc/nftables/afo.nft` |
| `zones/afo.xml` | `/etc/firewalld/zones/afo.xml` |
| `afo-firewall.service` | `/etc/systemd/system/afo-firewall.service` |
| `afo-firewall-apply` | `/usr/libexec/afo-firewall-apply` |
| `afo-firewall-status` | `/usr/libexec/afo-firewall-status` |

### Antivirus (from `system/security/antivirus/`)

| Source | Destination |
|---|---|
| `configs/clamd.conf` | `/etc/clamav/clamd.conf` (AFO settings; do not replace Debian's file wholesale — apply the AFO values) |
| `configs/freshclam.conf` | `/etc/clamav/freshclam.conf` (same note) |
| `systemd/afo-shield-onaccess.service` | `/etc/systemd/system/afo-shield-onaccess.service` |
| `systemd/afo-shield-freshclam.service` | `/etc/systemd/system/afo-shield-freshclam.service` |
| `systemd/afo-shield-freshclam.timer` | `/etc/systemd/system/afo-shield-freshclam.timer` |
| `scripts/afo-shield-ensure-dirs.sh` | `/usr/share/afo-shield/scripts/` |
| `scripts/afo-shield-set-prevention.sh` | `/usr/share/afo-shield/scripts/` |

### AFO Security app (from `desktop/afo-security/`)

Ship the app as AFO files (`/usr/share/afo/`, `/usr/lib/afo/`) following
the same pattern as the other AFO apps in `docs/desktop/AFO_BRAND_AND_APPS.md`:
`Main.qml`, `FirewallPanel.qml`, the compiled launcher host, and
`afo-security.desktop`. The app reads the firewall helper from
`/usr/libexec/afo-firewall-status` and the antivirus helpers from
`/usr/share/afo-shield/scripts`.

## 3. Services to enable at install time

- `afo-firewall.service` — enable. Keep `nftables.service` disabled
  (the AFO unit conflicts with it so the two never fight over the
  ruleset). `firewalld.service` is started by the AFO unit's apply
  script when firewalld is the manager.
- `clamav-daemon.service` — enable (Debian unit; only starts once
  signature databases exist).
- `afo-shield-onaccess.service` — enable (AFO clamonacc unit).
- `afo-shield-freshclam.timer` — enable (signature updates every 6h).
- Leave disabled: Debian's `clamav-clamonacc.service`,
  `clamav-freshclam.service`, `clamav-freshclam-once.timer` (the AFO
  units replace them; the Debian units are unmodified).

## 4. First-boot notes

- The firewall default policy is deny-incoming, allow outgoing and
  established/related, no service port open. See
  `docs/security/FIREWALL.md` for the full policy table.
- ClamAV needs a network signature download on first boot before
  `clamd` will start or on-access protection can run; the app reports
  this honestly until the databases exist.
- On-access prevention is off by default (detection + quarantine on
  write); it needs `CONFIG_FANOTIFY_ACCESS_PERMISSIONS` and costs
  performance. See `docs/security/ANTIVIRUS.md` for the honest limits.

## 5. What still needs a live-image check (after the next build)

1. Firewall on, default zone `afo`, target DROP; toggle off/on from the
   Security app; live `nft list ruleset` shows the AFO table.
2. Live Snap install equivalent for ClamAV: `freshclam` downloads real
   databases, `clamd` starts, clamonacc runs, EICAR test file is
   detected on access and quarantined.
3. Live `clamd` behaviour (daemon start/stop, scan via clamd) — on the
   dev host the container blocked service starts, so daemon behaviour
   was covered by the fake-command harness only.
