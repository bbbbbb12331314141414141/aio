# AFO Shield — system files (ClamAV configuration and units)

AFO-original configuration, systemd units and helper scripts for the
ClamAV-based antivirus in All For One. ClamAV itself stays
Debian-maintained: packages `clamav`, `clamav-daemon` and
`clamav-freshclam` (trixie 1.4.6+dfsg-1~deb13u1). Nothing here forks,
patches, rebuilds, replaces or shadows a Debian package.

## Layout

| Path | What it is |
| --- | --- |
| `configs/clamd.conf` | AFO clamd configuration → install as `/etc/clamav/clamd.conf`. Turns on-access scanning on (`ScanOnAccess yes`, watch `/home`), keeps Debian's other defaults, sets prevention off by default. |
| `configs/freshclam.conf` | AFO freshclam configuration → install as `/etc/clamav/freshclam.conf`. Debian defaults kept. |
| `systemd/afo-shield-onaccess.service` | AFO on-access unit: runs Debian's `clamonacc` as root, waits for clamd's socket, moves detections to `/var/lib/afo-shield/quarantine`. Replaces Debian's `clamav-clamonacc.service` (not enabled on the AFO image; Debian's unit file is not modified). |
| `systemd/afo-shield-freshclam.service` | One-shot `freshclam` + clamd reload. |
| `systemd/afo-shield-freshclam.timer` | Runs the update every 6 hours (more often than Debian's daily `clamav-freshclam-once.timer`, which stays disabled — its shipped default). |
| `scripts/afo-shield-ensure-dirs.sh` | Creates `/var/lib/afo-shield/quarantine` (root:clamav 0750). Run at image build. |
| `scripts/afo-shield-set-prevention.sh` | Sets `OnAccessPrevention` in clamd.conf and restarts clamav-daemon. Called by the app through pkexec. |

## Image-build wiring (recorded here — do not edit manifests in this change)

See `docs/security/ANTIVIRUS.md` for the exact manifest additions
and the live-build wiring steps for the next image build.

## Runtime locations

- Signatures: `/var/lib/clamav` (`main.cvd`, `daily.cvd`, `bytecode.cvd`)
- System quarantine (on-access): `/var/lib/afo-shield/quarantine`
- User quarantine (on-demand): `~/.local/share/afo-shield/quarantine`
- Scan history: `~/.local/share/afo-shield/scan-history.jsonl`
- On-demand exclusions: `~/.local/share/afo-shield/exclusions.conf`
- Logs: `/var/log/clamav/clamd.log`, `/var/log/clamav/clamonacc.log`,
  `/var/log/clamav/freshclam.log`
