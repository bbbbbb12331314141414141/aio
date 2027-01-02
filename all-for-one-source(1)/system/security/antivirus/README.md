# AFO Shield — system files (ClamAV configuration and units)

AFO-original configuration, systemd units and helper scripts for the
ClamAV-based antivirus in All For One. ClamAV itself stays
Debian-maintained: packages `clamav`, `clamav-daemon` and
`clamav-freshclam` (trixie 1.4.6+dfsg-1~deb13u1). Nothing here forks,
patches, rebuilds, replaces or shadows a Debian package.

## Layout

| Path | What it is |
| --- | --- |
| `configs/clamd.conf` | AFO clamd configuration → install as `/etc/clamav/clamd.conf`. Turns on-access scanning on (clamonacc, watch `/home`; deprecated `ScanOnAccess` not set), keeps Debian's other defaults, sets prevention off by default. |
| `configs/freshclam.conf` | AFO freshclam configuration → install as `/etc/clamav/freshclam.conf`. Debian defaults kept. |
| `systemd/afo-shield-onaccess.service` | AFO on-access unit: runs Debian's `clamonacc` as root, waits for clamd's socket, moves detections to `/var/lib/afo-shield/quarantine`. Replaces Debian's `clamav-clamonacc.service` (not enabled on the AFO image; Debian's unit file is not modified). |
| `systemd/afo-shield-freshclam.service` | One-shot `freshclam` + clamd reload. |
| `systemd/afo-shield-freshclam.timer` | Runs the update every 6 hours (more often than Debian's daily `clamav-freshclam-once.timer`, which stays disabled — its shipped default). |
| `systemd/afo-shield-signatures.service` | First signature download: condition-gated on missing `main.*`/`daily.*`, pulled in parallel at boot by `Wants=` from clamav-daemon/onaccess (no `After=`, so login never waits), retries silently every 5 min while offline, starts clamd + on-access when signatures land. Never boot-enabled. |
| `systemd/afo-shield-signatures.timer` | Backstop trigger for the first download, `OnBootSec=1min`, no randomized delay. Enable it. |
| `scripts/afo-shield-freshclam-run.sh` | Wrapper both freshclam units run: bounded network wait, lock against concurrent runs, starts/reloads clamd whenever usable signatures exist (even if freshclam failed part-way), propagates freshclam's exit code. |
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
