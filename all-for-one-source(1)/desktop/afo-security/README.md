# AFO Shield

An original All For One antivirus app. It is not a ClamTk fork: it
is a small QML front end over a C++ backend (`src/SecurityBackend.cpp`)
that asks the real system — `systemctl` for service state, the real
freshclam database files for signature age, real `clamscan` /
`clamdscan` runs for on-demand scans — whether the system is
protected, and performs real actions (start/stop on-access
protection, on-demand scans, signature updates, quarantine) while
reporting the real command, exit code and output.

ClamAV itself is Debian-maintained (packages `clamav`,
`clamav-daemon`, `clamav-freshclam`, `clamdscan` in trixie). AFO
ships only its own configuration, systemd units, this app, and two
helper scripts — see `docs/security/ANTIVIRUS.md` for the
architecture, the honest limits, and the manifest additions for the
next image build.

## Files

| File | What it is |
| --- | --- |
| `Main.qml` | The whole UI (1100×700): header, sidebar tabs (Overview, Scan, Quarantine, Exclusions, Firewall), status bar. Uses only `afo-brand` components and `AFOTheme`. |
| `src/main.cpp` | Tiny Qt 6 host: `QGuiApplication` + `QQmlApplicationEngine`, exposes the backend as `securityBackend`. Qt 6 ships no `qmlscene`, so this is the runtime. |
| `src/SecurityBackend.h` / `.cpp` | Protection state, signature age, on-demand scans, scan history, quarantine, exclusions, real-time toggle, signature updates, prevention toggle — all via `QProcess`, no shell. |
| `afo-security.sh` | Launcher: builds the host on first run (or when sources change), sets up the `AFO/Brand` import path, runs the app. |
| `afo-security.desktop` | Desktop entry (see Packaging below). |
| `tst_security.qml` | Headless runtime tests (qmltestrunner). |
| `tests/test_backend.cpp` + `tests/fakebin.h` + `tests/run.sh` | QtTest harness for the backend, using fake `systemctl` / `dpkg-query` / `clamscan` / `clamdscan` / `freshclam` / `pkexec` / `gzip` / `afo-firewall-status` commands on PATH (see Tests). |
| `FirewallPanel.qml` | Firewall tab panel — owned by another AFO worker. `Main.qml` loads it when the file exists and shows a clearly marked placeholder when it does not. Do not edit it here. |
| `.build/` | Build output of the launcher host (generated, not source). |

## How protection state is checked

On load (and on Refresh), the backend runs read-only queries:

- Packages: `dpkg-query -W -f='${Status}' clamav|clamav-daemon|clamav-freshclam`
  — installed only when the status is exactly `install ok installed`.
- Daemon: `systemctl is-active clamav-daemon.service`.
- On-access: `systemctl is-active afo-shield-onaccess.service` when
  that unit is loaded, else Debian's `clamav-clamonacc.service`
  when that is loaded, else "missing" (or "unknown" when there is no
  `systemctl` at all).
- fanotify: `CONFIG_FANOTIFY` / `CONFIG_FANOTIFY_ACCESS_PERMISSIONS`
  in `/proc/config.gz` (else `/boot/config-<release>`); "unknown"
  when the kernel config cannot be read.
- Prevention: the `OnAccessPrevention` line in
  `/etc/clamav/clamd.conf` (absent = `no`, Debian's default).
- Signatures: the newest `mtime` of `main.cvd` / `daily.cvd` /
  `bytecode.cvd` in `/var/lib/clamav`, plus the database version from
  `clamscan --version` (`ClamAV 1.5.5/28208/...` → `28208`).
- Last scan: the newest entry of
  `~/.local/share/afo-shield/scan-history.jsonl`.
- Quarantine: files in `~/.local/share/afo-shield/quarantine` plus
  `/var/lib/afo-shield/quarantine` when readable, each with its
  `.json` sidecar (original path, threat, time).

"Protected" is never shown unless the on-access unit is actually
active. When ClamAV is not installed, the Overview tab says so and
names the Debian packages to install.

## How actions really behave

- **Real-time protection on/off:** `pkexec systemctl start|stop
  <on-access unit>`; the state is re-queried afterwards and the
  button only reports success when the re-query confirms it.
- **On-demand scan:** `clamdscan --recursive --infected <path>` when
  clamd is running, else `clamscan --recursive --infected <path>`,
  with `--exclude=<pattern>` for each exclusion. Threats are parsed
  from the real output (`<path>: <Threat> FOUND`, `Scanned files:`,
  `Infected files:`); exit 0 = clean, 1 = infected, 2 = error. The
  run is appended to the scan history.
- **Update signatures:** `pkexec freshclam` (the 6-hour timer does
  this unattended on the image).
- **Quarantine:** moves the file into the user quarantine dir with a
  `.json` sidecar recording its original path and threat. Restore
  refuses when something already occupies the original path; Delete
  removes the file and its sidecar permanently. System quarantine
  entries are listed read-only unless writable.
- **Prevention toggle:** `pkexec
  afo-shield-set-prevention.sh yes|no` (edits `OnAccessPrevention`
  in `clamd.conf`, restarts `clamav-daemon`); success is the file
  actually saying what was asked, not just exit 0.

## Run it

```sh
./afo-security.sh
```

Build requirements (Debian packages): `g++`, `pkg-config`,
`qt6-base-dev`, `qt6-declarative-dev`. The script builds the launcher
host into `.build/` on first run. `afo-brand` must sit next to this
directory (`../afo-brand`); the script exposes it as `AFO/Brand` on
the QML import path via a temporary symlink tree.

## Tests

```sh
IMPORT_DIR=$(mktemp -d); mkdir -p "$IMPORT_DIR/AFO"
ln -sfn "$PWD/../afo-brand" "$IMPORT_DIR/AFO/Brand"
QML_XHR_ALLOW_FILE_READ=1 QML_IMPORT_PATH="$IMPORT_DIR" \
  xvfb-run -a /usr/lib/qt6/bin/qmltestrunner -input tst_security.qml
```

The tests use a stub backend (ClamAV installed, daemon running,
real-time off, signatures 2 days old, one recorded scan with one
threat) and cover protection status, signature age, last scan, the
real-time toggle, the scan flow with a threat and quarantine,
quarantine restore/delete, exclusions add/remove, the firewall panel
loading when present and the placeholder when absent, and the honest
no-backend display. `qmllint` can be run the same way:

```sh
/usr/lib/qt6/bin/qmllint -I "$IMPORT_DIR" Main.qml tst_security.qml FirewallPanel.qml
```

Note: `qmllint` 6.4.2 has gaps in its type database for QtQuick Controls
types; the runtime test above is authoritative.

The C++ backend has its own harness, which runs the real
`SecurityBackend` against fake system commands first on PATH (state
files in a fresh temp dir per test, so nothing on the real system is
started, stopped, installed or scanned):

```sh
cd tests && ./run.sh
```

It covers: the not-installed case, service-state detection
(including the Debian `clamav-clamonacc` fallback unit), fanotify
reporting, signature age parsing, clean/infected scans (EICAR),
daemon-down scanner fallback, exclusions, quarantine
move/restore/delete (including the refuse-when-target-exists case
and system-quarantine listing), the real-time toggle, the signature
update, the prevention toggle through the real helper script, and
the firewall status/toggle through the fake `afo-firewall-status`
helper (off/on/absent/unit-missing). **26/26 pass.**

Live verification done during development (2026-12-11, Ubuntu 24.04
host): `freshclam` downloaded real databases and `clamscan --version`
reported `ClamAV 1.5.5/28208/...`; a real `clamscan` run detected
the EICAR test file (`Eicar-Test-Signature FOUND`, exit 1). The
services were not started on the dev host (container `policy-rc.d`
blocks service starts), so live clamd/clamonacc behaviour is covered
by the fake-command harness above, not by a live daemon run; re-test
on the AFO image after the next build.

## Limits and next steps

1. **Synchronous backend calls.** `runScan` / `updateSignatures`
   block the UI thread while they run (the same limitation as the
   Store's installs). A real `clamscan` takes ~20 seconds just to
   load the database, and a full home scan takes minutes, during
   which the window does not repaint. A follow-up pass should move
   scans to a worker thread with progress signals.
2. **Firewall methods are in this backend.** `SecurityBackend`
   implements `firewallStatus()` (runs the real
   `afo-firewall-status` helper) and `setFirewallEnabled(bool)`
   (`pkexec systemctl start|stop afo-firewall.service`, live state
   re-queried afterwards). Verified live in the app: the Firewall tab
   shows real status and the configured policy, and the toggle refuses
   honestly when the unit is not installed. Backend tests: 26/26 (5
   firewall tests).
3. **No `apt` install path in the app.** When ClamAV is missing the
   app names the packages but does not offer to install them; a
   follow-up could add an Install button through the Store backend
   pattern (`pkexec apt install -y clamav clamav-daemon
   clamav-freshclam clamdscan`).
4. **Packaging.** `afo-security.desktop` uses `Exec=afo-security` /
   `Icon=afo-security`: the OS image must install `afo-security.sh`
   as `afo-security` on `PATH` (e.g. `/usr/bin/afo-security`) and
   install an icon under that name (the brand emblem in
   `../afo-brand/assets` is the intended artwork). The app itself
   must be installed next to `afo-brand` (or the launcher's
   `BRAND_DIR` adjusted) so the relative `../afo-brand` lookup keeps
   working.
