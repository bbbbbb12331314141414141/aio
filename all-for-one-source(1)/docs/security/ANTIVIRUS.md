# AFO Shield — Antivirus for All For One

AFO Shield is the All For One antivirus: an original AFO Security
app and AFO-original configuration around Debian's ClamAV. ClamAV
itself stays Debian-maintained — AFO does not fork, patch, rebuild,
replace, or shadow any Debian package. AFO ships only its own
configuration, its own systemd units, the app, and two helper
scripts.

## Verified package names (Debian 13 trixie)

Checked 2026-12-11 against `packages.debian.org` (trixie) and the
live Ubuntu 24.04 host (which carries the same packages at 1.5.5):

| Package | Version in trixie | What it provides | Verified how |
| --- | --- | --- | --- |
| `clamav` | 1.4.6+dfsg-1~deb13u1 | `clamscan` (command-line scanner) | packages.debian.org/trixie/clamav (amd64 + arm64) |
| `clamav-daemon` | 1.4.6+dfsg-1~deb13u1 | `clamd` (scanner daemon), `clamonacc` (on-access scanner), `clamav-daemon.service`, `clamav-clamonacc.service` | packages.debian.org/trixie/clamav-daemon + amd64 file list (`/usr/sbin/clamonacc`, `/usr/lib/systemd/system/clamav-clamonacc.service`) |
| `clamav-freshclam` | 1.4.6+dfsg-1~deb13u1 | `freshclam` (signature updater) | packages.debian.org/trixie/clamav-freshclam |
| `clamdscan` | 1.4.6+dfsg-1~deb13u1 | `clamdscan` (daemon client for fast scans) | Recommended by `clamav-daemon`; installed by default with it. Verified live: `clamdscan` was installed alongside `clamav-daemon` on the dev host |

**`clamonacc` is not a package.** There is no `clamonacc` binary
package in trixie; the `clamonacc` binary ships inside
`clamav-daemon` (`/usr/sbin/clamonacc`). Do not add `clamonacc` to
any manifest — `apt` would fail on an unknown package.

All four packages exist for both `amd64` and `arm64`.

## Architecture

```
                +------------------+
                |  freshclam        |  signatures from database.clamav.net
                |  (afo-shield-     |  every 6 h via afo-shield-freshclam.timer
                |   freshclam.timer)|
                +--------+---------+
                         | writes /var/lib/clamav/{main,daily,bytecode}.cvd
                         v
                +------------------+        fanotify (kernel)
                |  clamd            |<---------------------------+
                |  clamav-daemon    |  (holds signatures in RAM) |
                +--------+----------+                            |
                         ^                                       |
                         | local socket /run/clamav/clamd.ctl    |
                +--------+----------+        +------------------+
                |  clamonacc        |        |  clamscan /      |
                |  afo-shield-      +------->+  clamdscan        |
                |  onaccess.service | scan   |  (on-demand,     |
                |  watches /home    |        |   from the app)  |
                +------------------+        +------------------+
                         | move on detection
                         v
                /var/lib/afo-shield/quarantine   (system, on-access)
                ~/.local/share/afo-shield/quarantine (user, on-demand)
```

### Components

- **clamd** (`clamav-daemon.service`, Debian unit, enabled): the
  scanner daemon. Loads the signature databases into memory and
  answers scan requests over its local socket. It only starts when
  database files exist (Debian's unit has a
  `ConditionPathExistsGlob` on `main`/`daily`), so a first boot
  needs a successful `freshclam` run before the daemon — and
  therefore on-access protection — can start.
- **clamonacc** (`afo-shield-onaccess.service`, AFO unit): the
  on-access scanner. Runs as root, watches `/home` through the
  kernel's fanotify interface, and asks clamd to scan files as they
  are accessed. Detections are moved to
  `/var/lib/afo-shield/quarantine` (`--move`). It waits for clamd's
  socket before starting. It is AFO's replacement for Debian's
  `clamav-clamonacc.service` (which moves detections to
  `/root/quarantine`); Debian's unit file is not modified, it is
  simply not enabled.
- **freshclam** (`afo-shield-freshclam.timer` + `.service`, AFO):
  updates the signature databases every 6 hours
  (`00,06,12,18:00`, `Persistent=true`) and reloads clamd
  afterwards. Debian ships `clamav-freshclam.service` (a persistent
  daemon) and `clamav-freshclam-once.timer` (daily), both disabled
  by default; they stay disabled so only the AFO timer updates.
- **First download** (`afo-shield-signatures.service` + `.timer`,
  AFO): the image ships no signatures, so this condition-gated
  oneshot (runs only while `main.*` or `daily.*` is missing) is
  pulled into the boot transaction in parallel by `Wants=` from
  `clamav-daemon.service` (AFO drop-in) and
  `afo-shield-onaccess.service` — deliberately no `After=`
  ordering, so the greeter/login never wait for it — with the
  timer (`OnBootSec=1min`, no randomized delay) as backstop.
  Offline it fails after a bounded 90 s DNS wait and retries
  silently every 5 minutes (`Restart=on-failure`); when signatures
  land, its wrapper (`afo-shield-freshclam-run.sh`, also used by
  the 6-hour update) starts clamd + on-access even if freshclam
  exited non-zero after a partial download. Once signatures
  exist it condition-skips instantly and clamd starts directly.
  Added 2027-01-01 after Adrian's live test of ISO `94eb3ddf`
  found clamd dead: the previous timer-only first download
  (`OnBootSec=5min` + `RandomizedDelaySec=15min`, daemon start in
  `ExecStartPost=` which systemd skips when freshclam fails) could
  leave a fresh system unprotected for hours. Signatures are
  deliberately not shipped in the ISO: a first download is
  hundreds of MB that goes stale within a day, would need a
  build-time network fetch baked into the image, and would still
  need a freshclam update on first boot to be current — the
  bootstrap gets current signatures instead, silently.
- **On-demand scans** (`clamscan` / `clamdscan`): the app scans a
  chosen path. It prefers `clamdscan` when clamd is running (fast:
  the database is already loaded) and falls back to `clamscan`
  otherwise. Results are parsed from the scanner's real output
  (`<path>: <Threat> FOUND`, `Scanned files:`, `Infected files:`)
  and appended to the scan history.
- **AFO Shield app** (`desktop/afo-security/`): QML front end over
  `SecurityBackend` (C++/Qt, same pattern as the Store's
  `StoreBackend`). Every status comes from real system state —
  `systemctl` for service state, the real database files for
  signature age, real scan runs for history. See "Where each status
  value comes from" below.

### Configuration files (AFO-original)

| File in this repo | Installed as | Notes |
| --- | --- | --- |
| `system/security/antivirus/configs/clamd.conf` | `/etc/clamav/clamd.conf` | Debian defaults kept, except: `OnAccessIncludePath /home` (deprecated `ScanOnAccess` not set), `OnAccessExcludeUname clamav`, `OnAccessMaxFileSize 100M` (Debian default 5M), `OnAccessPrevention no` (default), `OnAccessExcludePath` for `/proc`, `/sys`, `/dev`, `/var/lib/clamav`, `/var/lib/afo-shield` |
| `system/security/antivirus/configs/freshclam.conf` | `/etc/clamav/freshclam.conf` | Debian defaults kept |
| `system/security/antivirus/systemd/afo-shield-onaccess.service` | `/usr/lib/systemd/system/afo-shield-onaccess.service` | Enable it |
| `system/security/antivirus/systemd/afo-shield-freshclam.service` | `/usr/lib/systemd/system/afo-shield-freshclam.service` | Triggered by the timer |
| `system/security/antivirus/systemd/afo-shield-freshclam.timer` | `/usr/lib/systemd/system/afo-shield-freshclam.timer` | Enable it |
| `system/security/antivirus/systemd/afo-shield-signatures.service` | `/etc/systemd/system/afo-shield-signatures.service` | First signature download; Wants=/timer-triggered, never boot-enabled |
| `system/security/antivirus/systemd/afo-shield-signatures.timer` | `/etc/systemd/system/afo-shield-signatures.timer` | Enable it |
| `system/security/antivirus/scripts/afo-shield-freshclam-run.sh` | `/usr/share/afo-shield/scripts/` | freshclam wrapper: starts/reloads clamd when signatures exist |
| `system/security/antivirus/scripts/afo-shield-ensure-dirs.sh` | run at image build | Creates `/var/lib/afo-shield/quarantine` (`root:clamav` 0750) |
| `system/security/antivirus/scripts/afo-shield-set-prevention.sh` | `/usr/share/afo-shield/scripts/` | Called by the app via pkexec to toggle `OnAccessPrevention` |

### Runtime locations

- Signatures: `/var/lib/clamav` (`main.cvd`, `daily.cvd`,
  `bytecode.cvd`, plus `.cvd.sign` files)
- System quarantine (on-access detections):
  `/var/lib/afo-shield/quarantine`
- User quarantine (on-demand detections):
  `~/.local/share/afo-shield/quarantine`
- Scan history: `~/.local/share/afo-shield/scan-history.jsonl`
  (one JSON object per line, newest last)
- On-demand exclusions:
  `~/.local/share/afo-shield/exclusions.conf` (one absolute path
  per line; on-access exclusions are separate, in `clamd.conf`)
- Logs: `/var/log/clamav/clamd.log`,
  `/var/log/clamav/clamonacc.log`, `/var/log/clamav/freshclam.log`

## Where each status value comes from

| App value | Source (no mocks) |
| --- | --- |
| Real-time protection on/off | `systemctl is-active afo-shield-onaccess.service` (or Debian's `clamav-clamonacc.service` when the AFO unit is not installed); "missing" when neither unit is loaded, "unknown" when `systemctl` is unavailable |
| Scanner daemon state | `systemctl is-active clamav-daemon.service` |
| Signature age / DB version | `mtime` of the newest of `main.cvd`/`daily.cvd`/`bytecode.cvd` in `/var/lib/clamav`; DB version from `clamscan --version` (`ClamAV 1.5.5/28208/...` → `28208`) |
| Engine version | `clamscan --version` |
| fanotify support | `CONFIG_FANOTIFY` / `CONFIG_FANOTIFY_ACCESS_PERMISSIONS` in `/proc/config.gz` (else `/boot/config-<release>`); "unknown" when the kernel config cannot be read |
| Prevention mode | `OnAccessPrevention` line in `/etc/clamav/clamd.conf` (absent = `no`, Debian default) |
| Last scan | Newest entry of `~/.local/share/afo-shield/scan-history.jsonl` |
| Quarantine list | Files in the user quarantine dir plus the system quarantine dir when readable, each with its `.json` sidecar (original path, threat, time) |
| Exclusions | `~/.local/share/afo-shield/exclusions.conf` |

When ClamAV is not installed, or a service is absent, the app says
so and names the exact fix (e.g. install the Debian packages) instead
of showing a guessed state. The same applies with no backend at all
(e.g. under `qmltestrunner` without the C++ host).

## Honest limits

- **Not as deeply integrated as Windows Defender.** ClamAV scans
  files; it cannot inspect a running process's memory, hook the
  kernel beyond fanotify file access, or clean an infection out of
  a running program. A detection means "this file matches a known
  signature" — investigate it, don't assume the system is clean
  because a scan found nothing.
- **Signature-based only.** ClamAV catches known threats. A brand
  new threat with no signature is invisible to it until the
  databases update, which is why the 6-hour timer matters — and why
  the app shows signature age prominently.
- **fanotify is required for real-time protection.** The kernel
  must be built with `CONFIG_FANOTIFY`. Prevention mode
  (blocking access until a file is scanned) additionally needs
  `CONFIG_FANOTIFY_ACCESS_PERMISSIONS`. Without fanotify,
  `clamonacc` fails to start and the app reports real-time
  protection as failed/missing. Debian's default kernels have both
  options enabled.
- **On-access scanning costs performance.** Every file access under
  `/home` goes through clamd. Prevention mode makes this worse —
  access blocks until the scan finishes — which is why AFO ships
  it off by default and the app explains the tradeoff when toggling
  it. Large files are capped at 100 MB per on-access scan
  (`OnAccessMaxFileSize`); larger files are still covered by
  on-demand scans.
- **First boot needs a signature download.** `clamav-daemon` will
  not start until `freshclam` has downloaded the databases, so
  real-time protection is unavailable until the first update
  succeeds (network required; `afo-shield-signatures.service`
  starts it in parallel with login and retries silently while
  offline). The app reports this as "scanner daemon not running"
  with the reason, not as "protected".
- **On-demand scans are synchronous.** Like the AFO Store's
  installs, `runScan` blocks the UI thread while the scanner runs.
  A full home-directory scan can take minutes (the scanner also
  takes ~20 seconds just to load the database for `clamscan`). A
  follow-up pass should move scans to a worker thread with
  progress.
- **Quarantine restore is conservative.** Restoring refuses when
  something already occupies the original path, and system
  quarantine entries (root-owned) cannot be restored or deleted
  from the app without administrator rights — the app says so
  instead of failing silently.
- **Exclusions are on-demand only.** The app's exclusion list is
  passed to `clamscan`/`clamdscan` as `--exclude` patterns. It does
  not affect on-access scanning; those paths live in `clamd.conf`
  (`OnAccessExcludePath`) and need administrator rights to change.

## Manifest additions for the next image build (record only)

Do not edit the manifests in this change — two image builds are
running. Add at the next build:

In `build/common/packages/services.list.chroot` (with the other
Debian-maintained system services):

```
clamav
clamav-daemon
clamav-freshclam
clamdscan
```

Notes:

- `clamav` pulls in `clamav-freshclam` (or `clamav-data`) as a
  dependency, and `clamav-daemon` recommends `clamdscan`; listing
  all four explicitly keeps the intent visible and survives a
  dependency change.
- Do **not** add `clamonacc` — it is not a package (see above).
- All four exist for `amd64` and `arm64`, so no architecture
  split is needed.
- AFO files to install at the same build (live-build
  includes.chroot / hooks — see `system/security/antivirus/README.md`):
  - `configs/clamd.conf` → `/etc/clamav/clamd.conf`
  - `configs/freshclam.conf` → `/etc/clamav/freshclam.conf`
  - `systemd/afo-shield-onaccess.service` →
    `/usr/lib/systemd/system/afo-shield-onaccess.service`
  - `systemd/afo-shield-freshclam.service` →
    `/usr/lib/systemd/system/afo-shield-freshclam.service`
  - `systemd/afo-shield-freshclam.timer` →
    `/usr/lib/systemd/system/afo-shield-freshclam.timer`
  - `scripts/afo-shield-set-prevention.sh` →
    `/usr/share/afo-shield/scripts/afo-shield-set-prevention.sh`
  - Run `scripts/afo-shield-ensure-dirs.sh` at build time.
  - Enable: `clamav-daemon.service`, `afo-shield-onaccess.service`,
    `afo-shield-freshclam.timer`. Leave Debian's
    `clamav-freshclam.service`, `clamav-freshclam-once.timer` and
    `clamav-clamonacc.service` disabled (their shipped defaults).
  - The AFO Shield app (`desktop/afo-security/`) installs as
    `afo-security` on `PATH` next to `afo-brand`, like the store
    (see `desktop/afo-security/README.md`).

## Tests

- C++ backend (`desktop/afo-security/tests/`): `cd tests && ./run.sh`
  — 21 tests against fake `systemctl`/`dpkg-query`/`clamscan`/
  `clamdscan`/`freshclam`/`pkexec`/`gzip`. Covers the not-installed
  case, service-state detection (including the Debian
  `clamav-clamonacc` fallback unit), fanotify reporting, signature
  age parsing, clean/infected scans (EICAR), daemon-down scanner
  fallback, exclusions, quarantine move/restore/delete (including
  the refuse-when-target-exists case and system-quarantine listing),
  real-time toggle, signature update, and the prevention toggle
  through the real helper script.
- QML app (`desktop/afo-security/tst_security.qml`): 13 tests under
  `qmltestrunner` with a stub backend — status/signature/last-scan
  display from real backend shapes, real-time toggle, scan flow
  with threat + quarantine, quarantine restore/delete, exclusions,
  firewall panel loading when present and placeholder when absent,
  and the honest no-backend display.
- Config tests (`tests/security/test_antivirus_config.py`): unit
  files, config contents, helper-script syntax, and the manifest
  additions recorded here. Run with
  `python3 -m unittest tests.security.test_antivirus_config -v`.

## Live verification done during development (2026-12-11, Ubuntu 24.04 host)

- `apt install clamav clamav-daemon` on the dev host; `freshclam`
  downloaded real databases (`main.cvd` v63, `daily.cvd` v28208,
  `bytecode.cvd` v339); `clamscan --version` →
  `ClamAV 1.5.5/28208/Fri Dec 11 06:28:04 2026`.
- A real `clamscan` run against the EICAR test file detected it
  (`Eicar-Test-Signature FOUND`, exit 1) with the summary format
  the backend parses (`Scanned files:`, `Infected files:`).
- `systemctl is-enabled` on the stock install confirmed
  `clamav-daemon` enabled, `clamav-clamonacc` /
  `clamav-freshclam` / `clamav-freshclam-once.timer` disabled.
- The services were not started on the dev host (container
  `policy-rc.d` blocks service starts), so live clamd/clamonacc
  behaviour is covered by the fake-command harness above, not by a
  live daemon run; re-test on the AFO image after the next build.
