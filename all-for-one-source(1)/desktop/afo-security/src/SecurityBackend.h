// SecurityBackend.h — AFO Shield antivirus backend.
//
// Reads real ClamAV state — service state via systemctl, signature
// age from the real freshclam database files in /var/lib/clamav,
// scan results from real clamscan/clamdscan runs — and performs
// real actions: start/stop on-access protection (via pkexec
// systemctl), on-demand scans, signature updates (pkexec freshclam),
// and quarantine move/restore/delete. It never claims a status it
// did not observe: when ClamAV is not installed, or a service is
// absent, the JSON says so with the exact fix.
//
// ClamAV itself is Debian-maintained (packages clamav,
// clamav-daemon, clamav-freshclam in trixie). AFO ships only its own
// configuration, its own systemd units, this app, and the helper
// scripts in system/security/antivirus/scripts/. See
// docs/security/ANTIVIRUS.md for the architecture and honest limits.
//
// Test hooks (environment variables, used by the QtTest harness):
//   AFO_SHIELD_DATA_DIR           app data dir (history, exclusions,
//                                 user quarantine) instead of
//                                 ~/.local/share/afo-shield
//   AFO_SHIELD_DB_DIR             signature database dir instead of
//                                 /var/lib/clamav
//   AFO_SHIELD_SYSTEM_QUARANTINE  system quarantine dir instead of
//                                 /var/lib/afo-shield/quarantine
//   AFO_SHIELD_CLAMD_CONF         clamd.conf path instead of
//                                 /etc/clamav/clamd.conf
//   AFO_SHIELD_HELPER_DIR         dir holding the helper scripts
//                                 instead of /usr/share/afo-shield/scripts
//   AFO_FIREWALL_STATUS_HELPER    afo-firewall-status helper path
//                                 instead of the installed one
//   AFO_FIREWALL_RULESET          nftables ruleset path passed to the
//                                 helper with --ruleset (configured
//                                 policy) instead of /etc/nftables/afo.nft
#pragma once

#include <QObject>
#include <QString>
#include <QStringList>

class SecurityBackend : public QObject
{
    Q_OBJECT
public:
    explicit SecurityBackend(QObject *parent = nullptr);

    // Overall protection state. Returns a JSON string:
    // {"clamavInstalled": bool, "clamdInstalled": bool,
    //  "freshclamInstalled": bool, "clamdscanInstalled": bool,
    //  "clamdActive": bool, "clamdUnitState": "active"|"inactive"|
    //  "missing"|"unknown",
    //  "onAccessActive": bool, "onAccessUnit": string,
    //  "onAccessUnitState": "active"|"inactive"|"missing"|"unknown",
    //  "fanotify": "yes"|"no"|"unknown", "fanotifyDetail": string,
    //  "prevention": "yes"|"no"|"unknown",
    //  "engineVersion": string, "message": string}
    // "onAccessUnit" is the unit that would be controlled:
    // afo-shield-onaccess.service when installed, else Debian's
    // clamav-clamonacc.service when that is installed, else "".
    Q_INVOKABLE QString checkStatus();

    // Signature database state. Returns a JSON string:
    // {"available": bool, "databaseDir": string,
    //  "files": [{"name": string, "size": int, "mtime": string}],
    //  "newestMtime": string, "ageSeconds": int, "ageText": string,
    //  "dbVersion": string, "engineVersion": string, "message": string}
    // ageSeconds is -1 when no database file exists. dbVersion is the
    // daily database version from `clamscan --version`
    // ("ClamAV 1.5.5/28208/Fri Dec 11 06:28:04 2026" -> "28208"); it
    // is "" when clamscan reports no database part (no signatures
    // downloaded yet, plain "ClamAV 1.5.5"), while engineVersion is
    // still "1.5.5" in that case.
    Q_INVOKABLE QString signatureInfo();

    // Runs a real on-demand scan of an absolute path that exists.
    // Prefers clamdscan when clamd is active, else clamscan.
    // Exclusions from exclusions() are passed as --exclude patterns.
    // The run is appended to the scan history. Returns a JSON string:
    // {"command": string, "scanner": "clamdscan"|"clamscan",
    //  "exitCode": int, "scannedFiles": int, "infectedFiles": int,
    //  "threats": [{"path": string, "name": string}],
    //  "durationSeconds": double, "ok": bool, "message": string}
    // "ok" is true only when the scan completed (exit 0 clean or
    // exit 1 with infections found and listed). Exit 2 is an error.
    Q_INVOKABLE QString runScan(const QString &path);

    // Last scan-history entries (newest first, at most 20). Returns
    // a JSON string: {"entries": [{"id": string, "startedAt": string,
    // "path": string, "scanner": string, "scannedFiles": int,
    // "infectedFiles": int, "durationSeconds": double,
    // "exitCode": int, "threats": [{"path": string, "name": string}]}],
    // "message": string}
    Q_INVOKABLE QString scanHistory();

    // Quarantined files, user quarantine plus the system quarantine
    // dir when it is readable. Returns a JSON string:
    // {"items": [{"id": string, "name": string, "originalPath": string,
    //  "threat": string, "quarantinedAt": string, "size": int,
    //  "origin": "on-demand"|"on-access", "writable": bool}],
    //  "message": string}
    Q_INVOKABLE QString quarantineList();

    // Moves a file into the user quarantine dir and records its
    // original path and the threat name in a sidecar .json file.
    // Returns a JSON string: {"ok": bool, "id": string, "message": string}
    Q_INVOKABLE QString quarantineFile(const QString &path,
                                       const QString &threat);

    // Moves a quarantined file back to its original path. Refuses
    // when something already occupies that path. Returns a JSON
    // string: {"ok": bool, "message": string}
    Q_INVOKABLE QString quarantineRestore(const QString &id);

    // Permanently deletes a quarantined file and its metadata.
    // Returns a JSON string: {"ok": bool, "message": string}
    Q_INVOKABLE QString quarantineDelete(const QString &id);

    // On-demand scan exclusions (absolute paths, one per line in
    // <data>/exclusions.conf). Returns a JSON string:
    // {"exclusions": [string], "message": string}
    Q_INVOKABLE QString exclusions();

    // Replaces the exclusion list (only absolute paths are kept).
    // Returns a JSON string: {"ok": bool, "exclusions": [string],
    // "message": string}
    Q_INVOKABLE QString setExclusions(const QStringList &exclusions);

    // Starts or stops real-time (on-access) protection through
    // pkexec systemctl on the resolved on-access unit. Returns a JSON
    // string: {"command": string, "exitCode": int, "active": bool,
    // "ok": bool, "message": string}. "active" is re-queried after
    // the command. Refuses up front when no on-access unit is
    // installed, with the exact fix.
    Q_INVOKABLE QString setRealTimeProtection(bool enabled);

    // Runs a signature update (pkexec freshclam). Returns a JSON
    // string: {"command": string, "exitCode": int, "stdout": string,
    // "stderr": string, "ok": bool, "message": string}
    Q_INVOKABLE QString updateSignatures();

    // Reads/writes the OnAccessPrevention setting in clamd.conf
    // (yes = block access until scanned, no = detect and quarantine
    // on write). The write runs the AFO helper script through
    // pkexec and restarts clamav-daemon. Returns a JSON string:
    // {"command": string, "exitCode": int, "prevention": string,
    //  "ok": bool, "message": string}
    Q_INVOKABLE QString setPrevention(bool enabled);

    // Home directory, for the QML scan-path default.
    Q_INVOKABLE QString homeDirectory();

    // Firewall status, from the real afo-firewall-status helper
    // (system/security/firewall/afo-firewall-status). Returns the
    // helper's JSON verbatim when it runs. When the helper is absent
    // the JSON still has the helper's shape (enabled false,
    // manager "none", firewalld/nftables installed false) with a
    // message naming the fix, so the Firewall panel can report the
    // absence honestly instead of guessing.
    Q_INVOKABLE QString firewallStatus();

    // Starts or stops the firewall through pkexec systemctl on
    // afo-firewall.service. Returns a JSON string:
    // {"command": string, "exitCode": int, "enabled": bool,
    //  "ok": bool, "message": string}. "enabled" is re-queried from
    // firewallStatus() after the command. Refuses up front when the
    // unit is not installed, with the exact fix.
    Q_INVOKABLE QString setFirewallEnabled(bool enabled);

    // --- Paths (also used by tests) -----------------------------------
    static QString dataDir();
    static QString databaseDir();
    static QString systemQuarantineDir();
    static QString clamdConfPath();
    static QString helperDir();
    // Path of the afo-firewall-status helper: AFO_FIREWALL_STATUS_HELPER
    // when set, else afo-firewall-status on PATH, else the installed
    // /usr/libexec/afo-firewall-status.
    static QString firewallStatusHelper();

private:
    struct ProcResult {
        int exitCode = -1;
        QString stdOut;
        QString stdErr;
        bool started = false;
        bool timedOut = false;
    };

    static ProcResult runProcess(const QString &program,
                                 const QStringList &args, int timeoutMs);
    static QString buildJson(const QJsonObject &obj);
    static QString tailText(const QString &text, int maxChars);
    // "active"|"inactive"|"missing"|"unknown" for a systemd unit.
    static QString unitState(const QString &unit);
    static bool unitLoaded(const QString &unit);
    // The on-access unit to control, "" when none is installed.
    static QString onAccessUnit();
    static QString fanotifyState(QString *detail);
    // Parses "ClamAV 1.5.5/28208/Fri Dec 11 06:28:04 2026" into
    // engine "1.5.5" and db version "28208". Also accepts the
    // no-database form "ClamAV 1.5.5" (engine set, db version "").
    static void parseClamscanVersion(const QString &text, QString *engine,
                                     QString *dbVersion);
    static QString ageTextFor(qint64 ageSeconds);
    static QString quarantineIdFor(const QString &fileName);
    // Moves a file, falling back to copy+remove across filesystems.
    static bool moveFile(const QString &from, const QString &to);
    static QString userQuarantineDir();
    static QString historyPath();
    static QString exclusionsPath();
    void appendHistory(const QJsonObject &entry);
    static QStringList readExclusions();
    static bool writeExclusions(const QStringList &exclusions);
};
