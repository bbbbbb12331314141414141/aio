// SecurityBackend.cpp — see SecurityBackend.h for the contract.
#include "SecurityBackend.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTextStream>

namespace {

QString toJson(const QJsonObject &obj)
{
    return QString::fromUtf8(QJsonDocument(obj).toJson(QJsonDocument::Compact));
}

QJsonObject parseJsonObject(const QString &json)
{
    QJsonDocument doc = QJsonDocument::fromJson(json.toUtf8());
    return doc.isObject() ? doc.object() : QJsonObject();
}

} // namespace

// --- Paths ---------------------------------------------------------------

QString SecurityBackend::dataDir()
{
    const QString override = QString::fromUtf8(qgetenv("AFO_SHIELD_DATA_DIR"));
    if (!override.isEmpty())
        return override;
    return QStandardPaths::writableLocation(
               QStandardPaths::AppLocalDataLocation)
        + QStringLiteral("/afo-shield");
}

QString SecurityBackend::databaseDir()
{
    const QString override = QString::fromUtf8(qgetenv("AFO_SHIELD_DB_DIR"));
    if (!override.isEmpty())
        return override;
    return QStringLiteral("/var/lib/clamav");
}

QString SecurityBackend::systemQuarantineDir()
{
    const QString override =
        QString::fromUtf8(qgetenv("AFO_SHIELD_SYSTEM_QUARANTINE"));
    if (!override.isEmpty())
        return override;
    return QStringLiteral("/var/lib/afo-shield/quarantine");
}

QString SecurityBackend::clamdConfPath()
{
    const QString override =
        QString::fromUtf8(qgetenv("AFO_SHIELD_CLAMD_CONF"));
    if (!override.isEmpty())
        return override;
    return QStringLiteral("/etc/clamav/clamd.conf");
}

QString SecurityBackend::helperDir()
{
    const QString override =
        QString::fromUtf8(qgetenv("AFO_SHIELD_HELPER_DIR"));
    if (!override.isEmpty())
        return override;
    return QStringLiteral("/usr/share/afo-shield/scripts");
}

QString SecurityBackend::userQuarantineDir()
{
    return dataDir() + QStringLiteral("/quarantine");
}

QString SecurityBackend::historyPath()
{
    return dataDir() + QStringLiteral("/scan-history.jsonl");
}

QString SecurityBackend::exclusionsPath()
{
    return dataDir() + QStringLiteral("/exclusions.conf");
}

// --- Small helpers --------------------------------------------------------

QString SecurityBackend::buildJson(const QJsonObject &obj)
{
    return toJson(obj);
}

QString SecurityBackend::tailText(const QString &text, int maxChars)
{
    if (text.size() <= maxChars)
        return text;
    return QStringLiteral("\u2026(output truncated)\u2026\n")
        + text.right(maxChars);
}

SecurityBackend::ProcResult SecurityBackend::runProcess(const QString &program,
                                                        const QStringList &args,
                                                        int timeoutMs)
{
    ProcResult result;
    QProcess proc;
    proc.setProgram(program);
    proc.setArguments(args);
    proc.start();
    if (!proc.waitForStarted(10000)) {
        result.stdErr = proc.errorString();
        return result;
    }
    result.started = true;
    if (!proc.waitForFinished(timeoutMs)) {
        result.timedOut = true;
        proc.kill();
        proc.waitForFinished(5000);
    }
    result.exitCode = proc.exitCode();
    result.stdOut = QString::fromUtf8(proc.readAllStandardOutput());
    result.stdErr = QString::fromUtf8(proc.readAllStandardError());
    return result;
}

bool SecurityBackend::moveFile(const QString &from, const QString &to)
{
    if (QFile::rename(from, to))
        return true;
    // Cross-filesystem move: copy then remove the original.
    if (!QFile::copy(from, to))
        return false;
    return QFile::remove(from);
}

void SecurityBackend::parseClamscanVersion(const QString &text, QString *engine,
                                           QString *dbVersion)
{
    // With a signature database installed, `clamscan --version`
    // prints "ClamAV 1.5.5/28208/Fri Dec 11 06:28:04 2026"
    // (engine/db-version/db-date). Without any database — e.g. a
    // fresh install that has not downloaded signatures yet — it
    // prints only "ClamAV 1.5.5", with no slash parts at all. The
    // engine version must still be reported in that case: the
    // binary is installed and runnable, only the signatures are
    // missing (signatureInfo() reports that separately). Requiring
    // the slash parts here made AFO Shield claim "Engine: unknown
    // (ClamAV not installed or not on PATH)" on exactly the systems
    // that most need the honest "no signatures yet" state.
    *engine = QString();
    *dbVersion = QString();
    static const QRegularExpression re(QStringLiteral(
        "^ClamAV\\s+([^/\\s]+)(?:/([^/\\s]+)(?:/.*)?)?$"));
    const QRegularExpressionMatch m =
        re.match(text.trimmed().section(QLatin1Char('\n'), 0, 0).trimmed());
    if (m.hasMatch()) {
        *engine = m.captured(1);
        // Empty when the output had no database part; never invent
        // a database version that clamscan did not report.
        *dbVersion = m.captured(2);
    }
}

QString SecurityBackend::ageTextFor(qint64 ageSeconds)
{
    if (ageSeconds < 0)
        return QStringLiteral("no signatures");
    if (ageSeconds < 3600) {
        const qint64 m = ageSeconds / 60;
        return m <= 1 ? QStringLiteral("less than a minute old")
                      : QString::number(m) + QStringLiteral(" minutes old");
    }
    if (ageSeconds < 86400) {
        const qint64 h = ageSeconds / 3600;
        return h == 1 ? QStringLiteral("1 hour old")
                      : QString::number(h) + QStringLiteral(" hours old");
    }
    const qint64 d = ageSeconds / 86400;
    return d == 1 ? QStringLiteral("1 day old")
                  : QString::number(d) + QStringLiteral(" days old");
}

QString SecurityBackend::quarantineIdFor(const QString &fileName)
{
    const QString stamp =
        QDateTime::currentDateTimeUtc().toString(QStringLiteral("yyyyMMddThhmmss"));
    QString safe = fileName;
    safe.replace(QRegularExpression(QStringLiteral("[^A-Za-z0-9._-]+")),
                 QStringLiteral("_"));
    if (safe.isEmpty())
        safe = QStringLiteral("file");
    return stamp + QStringLiteral("-") + safe;
}

// --- systemd / kernel state ------------------------------------------------

QString SecurityBackend::unitState(const QString &unit)
{
    const QString systemctl =
        QStandardPaths::findExecutable(QStringLiteral("systemctl"));
    if (systemctl.isEmpty())
        return QStringLiteral("unknown");
    ProcResult r = runProcess(systemctl,
                              {QStringLiteral("is-active"), QStringLiteral("--quiet"),
                               unit},
                              10000);
    if (!r.started)
        return QStringLiteral("unknown");
    if (r.exitCode == 0)
        return QStringLiteral("active");
    // is-active exits non-zero for inactive, failed, and missing
    // units alike; tell missing apart with `systemctl show`.
    ProcResult s = runProcess(systemctl,
                              {QStringLiteral("show"), QStringLiteral("-p"),
                               QStringLiteral("LoadState"), QStringLiteral("--value"),
                               unit},
                              10000);
    if (s.started && s.exitCode == 0
        && s.stdOut.trimmed() == QLatin1String("not-found"))
        return QStringLiteral("missing");
    return QStringLiteral("inactive");
}

bool SecurityBackend::unitLoaded(const QString &unit)
{
    // Only "active" and "inactive" prove the unit file is loaded.
    // "missing" means no such unit; "unknown" (no systemctl) proves
    // nothing either way, so it must not count as loaded.
    const QString state = unitState(unit);
    return state == QLatin1String("active")
        || state == QLatin1String("inactive");
}

QString SecurityBackend::onAccessUnit()
{
    if (unitLoaded(QStringLiteral("afo-shield-onaccess.service")))
        return QStringLiteral("afo-shield-onaccess.service");
    if (unitLoaded(QStringLiteral("clamav-clamonacc.service")))
        return QStringLiteral("clamav-clamonacc.service");
    return QString();
}

QString SecurityBackend::fanotifyState(QString *detail)
{
    // The kernel reports its fanotify build options in its config:
    // /proc/config.gz when enabled, else /boot/config-<release>.
    QString configText;
    const QString gzip = QStandardPaths::findExecutable(QStringLiteral("gzip"));
    if (!gzip.isEmpty()) {
        ProcResult r = runProcess(gzip,
                                  {QStringLiteral("-dc"),
                                   QStringLiteral("/proc/config.gz")},
                                  10000);
        if (r.started && r.exitCode == 0 && !r.stdOut.isEmpty())
            configText = r.stdOut;
    }
    if (configText.isEmpty()) {
        ProcResult uname = runProcess(QStringLiteral("uname"),
                                      {QStringLiteral("-r")}, 5000);
        const QString release = uname.stdOut.trimmed();
        if (!release.isEmpty()) {
            QFile f(QStringLiteral("/boot/config-") + release);
            if (f.open(QIODevice::ReadOnly | QIODevice::Text))
                configText = QString::fromUtf8(f.readAll());
        }
    }
    if (configText.isEmpty()) {
        *detail = QStringLiteral(
            "Kernel config not readable, so fanotify support cannot be "
            "confirmed. On-access protection still reports its own "
            "service state; if clamonacc cannot start, the service "
            "will show as failed.");
        return QStringLiteral("unknown");
    }
    const bool fanotify =
        configText.contains(QStringLiteral("CONFIG_FANOTIFY=y"));
    const bool accessPerm = configText.contains(
        QStringLiteral("CONFIG_FANOTIFY_ACCESS_PERMISSIONS=y"));
    if (!fanotify) {
        *detail = QStringLiteral(
            "This kernel was built without CONFIG_FANOTIFY, so "
            "on-access scanning cannot work on this system.");
        return QStringLiteral("no");
    }
    if (!accessPerm) {
        *detail = QStringLiteral(
            "This kernel has fanotify but not "
            "CONFIG_FANOTIFY_ACCESS_PERMISSIONS, so on-access scanning "
            "can detect threats but cannot block access to a file "
            "until it is scanned (prevention mode is unavailable).");
        return QStringLiteral("yes");
    }
    *detail = QStringLiteral(
        "Kernel fanotify support is present, including access "
        "permissions for prevention mode.");
    return QStringLiteral("yes");
}

// --- Constructor ------------------------------------------------------------

SecurityBackend::SecurityBackend(QObject *parent) : QObject(parent)
{
}

QString SecurityBackend::homeDirectory()
{
    return QDir::homePath();
}

// --- Status -----------------------------------------------------------------

QString SecurityBackend::checkStatus()
{
    QJsonObject out;
    const auto dpkgStatus = [&](const QString &package) -> bool {
        ProcResult r = runProcess(
            QStringLiteral("dpkg-query"),
            {QStringLiteral("-W"),
             QStringLiteral("-f=${Status}"), package},
            15000);
        return r.started && r.exitCode == 0
            && r.stdOut.trimmed() == QLatin1String("install ok installed");
    };

    const bool clamav = dpkgStatus(QStringLiteral("clamav"));
    const bool clamd = dpkgStatus(QStringLiteral("clamav-daemon"));
    const bool freshclam = dpkgStatus(QStringLiteral("clamav-freshclam"));
    const bool clamdscan =
        !QStandardPaths::findExecutable(QStringLiteral("clamdscan")).isEmpty();
    out[QStringLiteral("clamavInstalled")] = clamav;
    out[QStringLiteral("clamdInstalled")] = clamd;
    out[QStringLiteral("freshclamInstalled")] = freshclam;
    out[QStringLiteral("clamdscanInstalled")] = clamdscan;

    const QString clamdState = unitState(QStringLiteral("clamav-daemon.service"));
    out[QStringLiteral("clamdUnitState")] = clamdState;
    out[QStringLiteral("clamdActive")] = (clamdState == QLatin1String("active"));

    const QString unit = onAccessUnit();
    out[QStringLiteral("onAccessUnit")] = unit;
    QString onAccessState;
    if (!unit.isEmpty()) {
        onAccessState = unitState(unit);
    } else if (QStandardPaths::findExecutable(QStringLiteral("systemctl"))
                   .isEmpty()) {
        // No systemctl: we cannot tell whether a unit is installed.
        onAccessState = QStringLiteral("unknown");
    } else {
        onAccessState = QStringLiteral("missing");
    }
    out[QStringLiteral("onAccessUnitState")] = onAccessState;
    out[QStringLiteral("onAccessActive")] =
        (onAccessState == QLatin1String("active"));

    QString fanotifyDetail;
    const QString fanotify = fanotifyState(&fanotifyDetail);
    out[QStringLiteral("fanotify")] = fanotify;
    out[QStringLiteral("fanotifyDetail")] = fanotifyDetail;

    // OnAccessPrevention from clamd.conf (Debian default: absent = no).
    QString prevention = QStringLiteral("unknown");
    QFile conf(clamdConfPath());
    if (conf.open(QIODevice::ReadOnly | QIODevice::Text)) {
        const QString text = QString::fromUtf8(conf.readAll());
        static const QRegularExpression re(
            QStringLiteral("^\\s*OnAccessPrevention\\s+(\\S+)"),
            QRegularExpression::MultilineOption);
        const QRegularExpressionMatch m = re.match(text);
        prevention = m.hasMatch()
            ? (m.captured(1).toLower() == QLatin1String("yes")
                   ? QStringLiteral("yes")
                   : QStringLiteral("no"))
            : QStringLiteral("no");
    }
    out[QStringLiteral("prevention")] = prevention;

    // Engine version from clamscan, when the binary exists.
    QString engine;
    const QString clamscan =
        QStandardPaths::findExecutable(QStringLiteral("clamscan"));
    if (!clamscan.isEmpty()) {
        ProcResult r = runProcess(clamscan, {QStringLiteral("--version")}, 15000);
        if (r.started && r.exitCode == 0) {
            QString dbVersion;
            parseClamscanVersion(r.stdOut, &engine, &dbVersion);
        }
    }
    out[QStringLiteral("engineVersion")] = engine;

    QString message;
    if (!clamav && !clamd && !freshclam) {
        message = QStringLiteral(
            "ClamAV is not installed. Install the Debian packages "
            "clamav, clamav-daemon and clamav-freshclam, then start "
            "clamav-daemon and afo-shield-onaccess.");
    } else if (!clamd) {
        message = QStringLiteral(
            "clamav-daemon is not installed, so the scanner daemon and "
            "on-access protection are unavailable.");
    } else if (clamdState == QLatin1String("missing")) {
        message = QStringLiteral(
            "clamav-daemon is installed but its systemd unit is not "
            "loaded; systemctl cannot report its state.");
    } else if (clamdState != QLatin1String("active")) {
        message = QStringLiteral(
            "clamav-daemon is installed but not running. Start it with: "
            "sudo systemctl start clamav-daemon");
    } else if (unit.isEmpty()) {
        message = QStringLiteral(
            "clamav-daemon is running, but no on-access unit is "
            "installed (expected afo-shield-onaccess.service).");
    } else if (onAccessState != QLatin1String("active")) {
        message = QStringLiteral("Real-time protection is off.");
    } else {
        message = QStringLiteral("Real-time protection is on.");
    }
    out[QStringLiteral("message")] = message;
    return buildJson(out);
}

// --- Signatures ---------------------------------------------------------------

QString SecurityBackend::signatureInfo()
{
    QJsonObject out;
    const QString dir = databaseDir();
    out[QStringLiteral("databaseDir")] = dir;

    static const QStringList dbNames = {
        QStringLiteral("main.cvd"), QStringLiteral("main.cld"),
        QStringLiteral("daily.cvd"), QStringLiteral("daily.cld"),
        QStringLiteral("bytecode.cvd"), QStringLiteral("bytecode.cld"),
    };
    QJsonArray files;
    QDateTime newest;
    for (const QString &name : dbNames) {
        QFileInfo info(dir + QLatin1Char('/') + name);
        if (!info.exists() || !info.isFile())
            continue;
        QJsonObject f;
        f[QStringLiteral("name")] = name;
        f[QStringLiteral("size")] = static_cast<qint64>(info.size());
        f[QStringLiteral("mtime")] =
            info.lastModified().toUTC().toString(Qt::ISODate);
        files.append(f);
        if (!newest.isValid() || info.lastModified() > newest)
            newest = info.lastModified();
    }
    out[QStringLiteral("files")] = files;
    const bool available = !files.isEmpty();
    out[QStringLiteral("available")] = available;
    qint64 ageSeconds = -1;
    if (available) {
        ageSeconds = QDateTime::currentDateTimeUtc().toSecsSinceEpoch()
            - newest.toUTC().toSecsSinceEpoch();
        if (ageSeconds < 0)
            ageSeconds = 0;
        out[QStringLiteral("newestMtime")] =
            newest.toUTC().toString(Qt::ISODate);
    }
    out[QStringLiteral("ageSeconds")] = ageSeconds;
    out[QStringLiteral("ageText")] = ageTextFor(ageSeconds);

    QString engine;
    QString dbVersion;
    const QString clamscan =
        QStandardPaths::findExecutable(QStringLiteral("clamscan"));
    if (!clamscan.isEmpty()) {
        ProcResult r = runProcess(clamscan, {QStringLiteral("--version")}, 15000);
        if (r.started && r.exitCode == 0)
            parseClamscanVersion(r.stdOut, &engine, &dbVersion);
    }
    out[QStringLiteral("engineVersion")] = engine;
    out[QStringLiteral("dbVersion")] = dbVersion;
    out[QStringLiteral("message")] = available
        ? QString()
        : QStringLiteral(
              "No signature database files found in ") + dir
              + QStringLiteral(". Run a signature update first.");
    return buildJson(out);
}

// --- On-demand scan -------------------------------------------------------------

QStringList SecurityBackend::readExclusions()
{
    QStringList result;
    QFile f(exclusionsPath());
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
        return result;
    QTextStream in(&f);
    while (!in.atEnd()) {
        const QString line = in.readLine().trimmed();
        if (!line.isEmpty() && line.startsWith(QLatin1Char('/')))
            result << line;
    }
    return result;
}

bool SecurityBackend::writeExclusions(const QStringList &exclusions)
{
    QDir().mkpath(dataDir());
    QFile f(exclusionsPath());
    if (!f.open(QIODevice::WriteOnly | QIODevice::Text | QIODevice::Truncate))
        return false;
    QTextStream out(&f);
    for (const QString &line : exclusions)
        out << line << '\n';
    return true;
}

QString SecurityBackend::exclusions()
{
    QJsonObject out;
    QJsonArray arr;
    for (const QString &e : readExclusions())
        arr.append(e);
    out[QStringLiteral("exclusions")] = arr;
    out[QStringLiteral("message")] = QString();
    return buildJson(out);
}

QString SecurityBackend::setExclusions(const QStringList &exclusions)
{
    QJsonObject out;
    QStringList kept;
    for (const QString &e : exclusions) {
        const QString trimmed = e.trimmed();
        if (trimmed.startsWith(QLatin1Char('/')) && !kept.contains(trimmed))
            kept << trimmed;
    }
    const bool ok = writeExclusions(kept);
    QJsonArray arr;
    for (const QString &e : kept)
        arr.append(e);
    out[QStringLiteral("ok")] = ok;
    out[QStringLiteral("exclusions")] = arr;
    out[QStringLiteral("message")] = ok
        ? QString()
        : QStringLiteral("Could not write ") + exclusionsPath();
    return buildJson(out);
}

void SecurityBackend::appendHistory(const QJsonObject &entry)
{
    QDir().mkpath(dataDir());
    QFile f(historyPath());
    if (!f.open(QIODevice::Append | QIODevice::Text))
        return;
    QTextStream out(&f);
    out << QString::fromUtf8(
               QJsonDocument(entry).toJson(QJsonDocument::Compact))
        << '\n';
}

QString SecurityBackend::runScan(const QString &path)
{
    QJsonObject out;
    const QDateTime started = QDateTime::currentDateTimeUtc();
    auto fail = [&](const QString &message) {
        out[QStringLiteral("command")] = QString();
        out[QStringLiteral("scanner")] = QString();
        out[QStringLiteral("exitCode")] = -1;
        out[QStringLiteral("scannedFiles")] = 0;
        out[QStringLiteral("infectedFiles")] = 0;
        out[QStringLiteral("threats")] = QJsonArray();
        out[QStringLiteral("durationSeconds")] = 0.0;
        out[QStringLiteral("ok")] = false;
        out[QStringLiteral("message")] = message;
        return buildJson(out);
    };

    const QString clean = QDir::cleanPath(path.trimmed());
    if (!clean.startsWith(QLatin1Char('/')))
        return fail(QStringLiteral("Scan path must be absolute: ") + path);
    QFileInfo info(clean);
    if (!info.exists())
        return fail(QStringLiteral("Scan path does not exist: ") + clean);

    // Prefer the daemon client when clamd is actually running; it
    // reuses the loaded database instead of reloading it per scan.
    const bool daemonActive =
        unitState(QStringLiteral("clamav-daemon.service"))
        == QLatin1String("active");
    QString scanner;
    QString scannerPath;
    if (daemonActive) {
        scannerPath = QStandardPaths::findExecutable(QStringLiteral("clamdscan"));
        if (!scannerPath.isEmpty())
            scanner = QStringLiteral("clamdscan");
    }
    if (scanner.isEmpty()) {
        scannerPath = QStandardPaths::findExecutable(QStringLiteral("clamscan"));
        if (!scannerPath.isEmpty())
            scanner = QStringLiteral("clamscan");
    }
    if (scanner.isEmpty())
        return fail(QStringLiteral(
            "Neither clamscan nor clamdscan is installed. Install the "
            "Debian clamav package (clamscan) and clamav-daemon "
            "(clamdscan)."));

    QStringList args = {QStringLiteral("--recursive"),
                        QStringLiteral("--infected")};
    for (const QString &ex : readExclusions()) {
        // clamscan --exclude takes a regex matched against the full
        // path; escape the literal path so it matches exactly.
        args << QStringLiteral("--exclude=")
                    + QRegularExpression::escape(ex);
    }
    args << clean;
    const QString command = scanner + QStringLiteral(" --recursive --infected ")
        + (readExclusions().isEmpty()
               ? QString()
               : QStringLiteral("[exclusions] "))
        + clean;

    ProcResult r = runProcess(scannerPath, args, 1800000);
    const double duration =
        started.secsTo(QDateTime::currentDateTimeUtc());
    // QProcess output is only complete after waitForFinished; the
    // duration above is coarse but honest (whole seconds).
    QJsonArray threats;
    int scannedFiles = 0;
    int infectedFiles = 0;
    if (r.started && !r.timedOut) {
        static const QRegularExpression foundRe(
            QStringLiteral("^(.+):\\s+(.+)\\s+FOUND\\s*$"),
            QRegularExpression::MultilineOption);
        QRegularExpressionMatchIterator it =
            foundRe.globalMatch(r.stdOut);
        while (it.hasNext()) {
            const QRegularExpressionMatch m = it.next();
            QJsonObject t;
            t[QStringLiteral("path")] = m.captured(1);
            t[QStringLiteral("name")] = m.captured(2);
            threats.append(t);
        }
        static const QRegularExpression scannedRe(
            QStringLiteral("^Scanned files:\\s+(\\d+)"),
            QRegularExpression::MultilineOption);
        static const QRegularExpression infectedRe(
            QStringLiteral("^Infected files:\\s+(\\d+)"),
            QRegularExpression::MultilineOption);
        const QRegularExpressionMatch sm = scannedRe.match(r.stdOut);
        if (sm.hasMatch())
            scannedFiles = sm.captured(1).toInt();
        const QRegularExpressionMatch im = infectedRe.match(r.stdOut);
        if (im.hasMatch())
            infectedFiles = im.captured(1).toInt();
    }

    const bool ok = r.started && !r.timedOut
        && (r.exitCode == 0 || r.exitCode == 1);
    QJsonObject entry;
    entry[QStringLiteral("id")] =
        started.toString(QStringLiteral("yyyyMMddThhmmss")) + QStringLiteral("-")
        + QString::number(started.toMSecsSinceEpoch() % 1000);
    entry[QStringLiteral("startedAt")] = started.toString(Qt::ISODate);
    entry[QStringLiteral("path")] = clean;
    entry[QStringLiteral("scanner")] = scanner;
    entry[QStringLiteral("scannedFiles")] = scannedFiles;
    entry[QStringLiteral("infectedFiles")] = infectedFiles;
    entry[QStringLiteral("threats")] = threats;
    entry[QStringLiteral("durationSeconds")] = duration;
    entry[QStringLiteral("exitCode")] = r.timedOut ? -2 : r.exitCode;
    appendHistory(entry);

    out[QStringLiteral("command")] = command;
    out[QStringLiteral("scanner")] = scanner;
    out[QStringLiteral("exitCode")] = r.timedOut ? -2 : r.exitCode;
    out[QStringLiteral("scannedFiles")] = scannedFiles;
    out[QStringLiteral("infectedFiles")] = infectedFiles;
    out[QStringLiteral("threats")] = threats;
    out[QStringLiteral("durationSeconds")] = duration;
    out[QStringLiteral("ok")] = ok;
    out[QStringLiteral("message")] =
        !r.started ? QStringLiteral("The scanner could not be started: ")
                         + r.stdErr
        : r.timedOut ? QStringLiteral("The scan timed out after 30 minutes.")
        : r.exitCode == 2 ? QStringLiteral("The scanner reported an error: ")
                                + tailText(r.stdErr, 1000)
        : QString();
    return buildJson(out);
}

QString SecurityBackend::scanHistory()
{
    QJsonObject out;
    QJsonArray entries;
    QFile f(historyPath());
    if (f.open(QIODevice::ReadOnly | QIODevice::Text)) {
        QTextStream in(&f);
        QStringList lines;
        while (!in.atEnd())
            lines << in.readLine();
        // Newest first, at most 20.
        for (int i = lines.size() - 1; i >= 0 && entries.size() < 20; --i) {
            const QString line = lines.at(i).trimmed();
            if (line.isEmpty())
                continue;
            QJsonObject e = parseJsonObject(line);
            if (!e.isEmpty())
                entries.append(e);
        }
    }
    out[QStringLiteral("entries")] = entries;
    out[QStringLiteral("message")] = entries.isEmpty()
        ? QStringLiteral("No scans have been run yet.")
        : QString();
    return buildJson(out);
}

// --- Quarantine ---------------------------------------------------------------

QString SecurityBackend::quarantineList()
{
    QJsonObject out;
    QJsonArray items;
    const struct {
        QString dir;
        QString origin;
    } locations[] = {
        {userQuarantineDir(), QStringLiteral("on-demand")},
        {systemQuarantineDir(), QStringLiteral("on-access")},
    };
    for (const auto &loc : locations) {
        QDir dir(loc.dir);
        if (!dir.exists())
            continue;
        const QFileInfoList entries = dir.entryInfoList(
            QDir::Files | QDir::NoDotAndDotDot, QDir::Time);
        for (const QFileInfo &fi : entries) {
            if (fi.suffix() == QLatin1String("json"))
                continue; // metadata sidecar, listed with its file
            QJsonObject item;
            item[QStringLiteral("id")] = fi.fileName();
            item[QStringLiteral("name")] = fi.fileName();
            item[QStringLiteral("originalPath")] = QString();
            item[QStringLiteral("threat")] = QString();
            item[QStringLiteral("quarantinedAt")] =
                fi.lastModified().toUTC().toString(Qt::ISODate);
            item[QStringLiteral("size")] = static_cast<qint64>(fi.size());
            item[QStringLiteral("origin")] = loc.origin;
            item[QStringLiteral("writable")] = fi.isWritable();
            QFile meta(loc.dir + QLatin1Char('/') + fi.fileName()
                       + QStringLiteral(".json"));
            if (meta.open(QIODevice::ReadOnly | QIODevice::Text)) {
                QJsonObject m = parseJsonObject(
                    QString::fromUtf8(meta.readAll()));
                if (m.contains(QStringLiteral("originalPath")))
                    item[QStringLiteral("originalPath")] =
                        m.value(QStringLiteral("originalPath")).toString();
                if (m.contains(QStringLiteral("threat")))
                    item[QStringLiteral("threat")] =
                        m.value(QStringLiteral("threat")).toString();
                if (m.contains(QStringLiteral("quarantinedAt")))
                    item[QStringLiteral("quarantinedAt")] =
                        m.value(QStringLiteral("quarantinedAt")).toString();
                if (m.contains(QStringLiteral("name")))
                    item[QStringLiteral("name")] =
                        m.value(QStringLiteral("name")).toString();
            }
            items.append(item);
        }
    }
    out[QStringLiteral("items")] = items;
    out[QStringLiteral("message")] = items.isEmpty()
        ? QStringLiteral("Quarantine is empty.")
        : QString();
    return buildJson(out);
}

QString SecurityBackend::quarantineFile(const QString &path,
                                        const QString &threat)
{
    QJsonObject out;
    const QString clean = QDir::cleanPath(path.trimmed());
    QFileInfo info(clean);
    if (!info.exists() || !info.isFile()) {
        out[QStringLiteral("ok")] = false;
        out[QStringLiteral("message")] =
            QStringLiteral("File does not exist: ") + clean;
        return buildJson(out);
    }
    QDir().mkpath(userQuarantineDir());
    const QString id = quarantineIdFor(info.fileName());
    const QString dest = userQuarantineDir() + QLatin1Char('/') + id;
    if (!moveFile(clean, dest)) {
        out[QStringLiteral("ok")] = false;
        out[QStringLiteral("message")] =
            QStringLiteral("Could not move ") + clean
            + QStringLiteral(" to quarantine.");
        return buildJson(out);
    }
    QJsonObject meta;
    meta[QStringLiteral("id")] = id;
    meta[QStringLiteral("name")] = info.fileName();
    meta[QStringLiteral("originalPath")] = clean;
    meta[QStringLiteral("threat")] = threat;
    meta[QStringLiteral("quarantinedAt")] =
        QDateTime::currentDateTimeUtc().toString(Qt::ISODate);
    meta[QStringLiteral("size")] = static_cast<qint64>(info.size());
    meta[QStringLiteral("origin")] = QStringLiteral("on-demand");
    QFile metaFile(dest + QStringLiteral(".json"));
    if (metaFile.open(QIODevice::WriteOnly | QIODevice::Text))
        metaFile.write(QJsonDocument(meta).toJson(QJsonDocument::Compact));
    out[QStringLiteral("ok")] = true;
    out[QStringLiteral("id")] = id;
    out[QStringLiteral("message")] = QString();
    return buildJson(out);
}

namespace {
// Finds a quarantined file by id in the user dir first, then the
// system dir. Returns the full path, or "" when not found.
QString findQuarantined(const QString &id, QString *dirOut)
{
    for (const QString &dir :
         {SecurityBackend::dataDir() + QStringLiteral("/quarantine"),
          SecurityBackend::systemQuarantineDir()}) {
        const QString candidate = dir + QLatin1Char('/') + id;
        if (QFileInfo::exists(candidate)) {
            if (dirOut)
                *dirOut = dir;
            return candidate;
        }
    }
    return QString();
}
} // namespace

QString SecurityBackend::quarantineRestore(const QString &id)
{
    QJsonObject out;
    if (id.contains(QLatin1Char('/')) || id.contains(QStringLiteral(".."))) {
        out[QStringLiteral("ok")] = false;
        out[QStringLiteral("message")] =
            QStringLiteral("Invalid quarantine id: ") + id;
        return buildJson(out);
    }
    QString dir;
    const QString src = findQuarantined(id, &dir);
    if (src.isEmpty()) {
        out[QStringLiteral("ok")] = false;
        out[QStringLiteral("message")] =
            QStringLiteral("No quarantined file with id: ") + id;
        return buildJson(out);
    }
    QString originalPath;
    QFile meta(src + QStringLiteral(".json"));
    if (meta.open(QIODevice::ReadOnly | QIODevice::Text)) {
        QJsonObject m = parseJsonObject(QString::fromUtf8(meta.readAll()));
        originalPath = m.value(QStringLiteral("originalPath")).toString();
    }
    if (originalPath.isEmpty()) {
        out[QStringLiteral("ok")] = false;
        out[QStringLiteral("message")] =
            QStringLiteral("No recorded original path for ") + id
            + QStringLiteral("; restore it manually from the quarantine "
                            "directory.");
        return buildJson(out);
    }
    if (QFileInfo::exists(originalPath)) {
        out[QStringLiteral("ok")] = false;
        out[QStringLiteral("message")] =
            QStringLiteral("Cannot restore: something already exists at ")
            + originalPath;
        return buildJson(out);
    }
    QDir().mkpath(QFileInfo(originalPath).absolutePath());
    if (!moveFile(src, originalPath)) {
        out[QStringLiteral("ok")] = false;
        out[QStringLiteral("message")] =
            QStringLiteral("Could not move ") + id + QStringLiteral(" back to ")
            + originalPath;
        return buildJson(out);
    }
    QFile::remove(src + QStringLiteral(".json"));
    out[QStringLiteral("ok")] = true;
    out[QStringLiteral("message")] = QString();
    return buildJson(out);
}

QString SecurityBackend::quarantineDelete(const QString &id)
{
    QJsonObject out;
    if (id.contains(QLatin1Char('/')) || id.contains(QStringLiteral(".."))) {
        out[QStringLiteral("ok")] = false;
        out[QStringLiteral("message")] =
            QStringLiteral("Invalid quarantine id: ") + id;
        return buildJson(out);
    }
    QString dir;
    const QString src = findQuarantined(id, &dir);
    if (src.isEmpty()) {
        out[QStringLiteral("ok")] = false;
        out[QStringLiteral("message")] =
            QStringLiteral("No quarantined file with id: ") + id;
        return buildJson(out);
    }
    const bool removed = QFile::remove(src);
    QFile::remove(src + QStringLiteral(".json"));
    out[QStringLiteral("ok")] = removed;
    out[QStringLiteral("message")] = removed
        ? QString()
        : QStringLiteral("Could not delete ") + src
              + QStringLiteral(" (check permissions; system quarantine "
                              "entries need administrator rights).");
    return buildJson(out);
}

// --- Privileged actions ---------------------------------------------------------

QString SecurityBackend::setRealTimeProtection(bool enabled)
{
    QJsonObject out;
    const QString unit = onAccessUnit();
    const QString command = enabled
        ? QStringLiteral("pkexec systemctl start ") + unit
        : QStringLiteral("pkexec systemctl stop ") + unit;
    auto fail = [&](int code, const QString &message) {
        out[QStringLiteral("command")] = command;
        out[QStringLiteral("exitCode")] = code;
        out[QStringLiteral("active")] = false;
        out[QStringLiteral("ok")] = false;
        out[QStringLiteral("message")] = message;
        return buildJson(out);
    };
    if (unit.isEmpty()) {
        return fail(-1,
                    QStringLiteral(
                        "No on-access unit is installed. On the AFO image "
                        "this is afo-shield-onaccess.service (see "
                        "docs/security/ANTIVIRUS.md); on a stock Debian "
                        "system it is clamav-clamonacc.service from the "
                        "clamav-daemon package."));
    }
    const QString pkexec =
        QStandardPaths::findExecutable(QStringLiteral("pkexec"));
    if (pkexec.isEmpty()) {
        return fail(-1,
                    QStringLiteral(
                        "pkexec is not available, so AFO Shield cannot ask "
                        "for administrator rights. Run this in a terminal "
                        "instead: ")
                        + command);
    }
    ProcResult r = runProcess(
        pkexec,
        {QStringLiteral("systemctl"), enabled ? QStringLiteral("start")
                                             : QStringLiteral("stop"),
         unit},
        120000);
    const bool active =
        unitState(unit) == QLatin1String("active");
    out[QStringLiteral("command")] = command;
    out[QStringLiteral("exitCode")] = r.timedOut ? -2 : r.exitCode;
    out[QStringLiteral("active")] = active;
    out[QStringLiteral("ok")] = (r.exitCode == 0)
        && (enabled ? active : !active);
    out[QStringLiteral("message")] = r.timedOut
        ? QStringLiteral("The command timed out.")
        : (out[QStringLiteral("ok")].toBool()
               ? QString()
               : QStringLiteral("systemctl reported: ")
                     + tailText(r.stdErr, 1000));
    return buildJson(out);
}

QString SecurityBackend::updateSignatures()
{
    QJsonObject out;
    const QString command = QStringLiteral("pkexec freshclam");
    const QString freshclam =
        QStandardPaths::findExecutable(QStringLiteral("freshclam"));
    if (freshclam.isEmpty()) {
        out[QStringLiteral("command")] = command;
        out[QStringLiteral("exitCode")] = -1;
        out[QStringLiteral("stdout")] = QString();
        out[QStringLiteral("stderr")] = QString();
        out[QStringLiteral("ok")] = false;
        out[QStringLiteral("message")] = QStringLiteral(
            "freshclam is not installed. Install the Debian "
            "clamav-freshclam package.");
        return buildJson(out);
    }
    const QString pkexec =
        QStandardPaths::findExecutable(QStringLiteral("pkexec"));
    if (pkexec.isEmpty()) {
        out[QStringLiteral("command")] = command;
        out[QStringLiteral("exitCode")] = -1;
        out[QStringLiteral("stdout")] = QString();
        out[QStringLiteral("stderr")] = QString();
        out[QStringLiteral("ok")] = false;
        out[QStringLiteral("message")] = QStringLiteral(
            "pkexec is not available, so AFO Shield cannot ask for "
            "administrator rights. Run this in a terminal instead: ")
            + command;
        return buildJson(out);
    }
    // freshclam as root updates /var/lib/clamav, which the user
    // cannot write; hence pkexec. The timer does this unattended.
    ProcResult r = runProcess(pkexec, {QStringLiteral("freshclam")}, 600000);
    out[QStringLiteral("command")] = command;
    out[QStringLiteral("exitCode")] = r.timedOut ? -2 : r.exitCode;
    out[QStringLiteral("stdout")] = tailText(r.stdOut, 4000);
    out[QStringLiteral("stderr")] = tailText(r.stdErr, 4000);
    out[QStringLiteral("ok")] = r.exitCode == 0;
    out[QStringLiteral("message")] = r.timedOut
        ? QStringLiteral("The signature update timed out after 10 minutes.")
        : (r.exitCode == 0
               ? QString()
               : QStringLiteral("freshclam failed; see the output above."));
    return buildJson(out);
}

QString SecurityBackend::setPrevention(bool enabled)
{
    QJsonObject out;
    const QString script = helperDir()
        + QStringLiteral("/afo-shield-set-prevention.sh");
    const QString command = QStringLiteral("pkexec ")
        + script + (enabled ? QStringLiteral(" yes") : QStringLiteral(" no"));
    auto fail = [&](int code, const QString &message) {
        out[QStringLiteral("command")] = command;
        out[QStringLiteral("exitCode")] = code;
        out[QStringLiteral("prevention")] =
            enabled ? QStringLiteral("no") : QStringLiteral("yes");
        out[QStringLiteral("ok")] = false;
        out[QStringLiteral("message")] = message;
        return buildJson(out);
    };
    if (!QFileInfo::exists(script)) {
        return fail(-1,
                    QStringLiteral(
                        "The AFO helper script is not installed: ")
                        + script
                        + QStringLiteral(". On the AFO image it ships in "
                                        "/usr/share/afo-shield/scripts/; "
                                        "edit OnAccessPrevention in ")
                        + clamdConfPath()
                        + QStringLiteral(" by hand and restart "
                                        "clamav-daemon."));
    }
    const QString pkexec =
        QStandardPaths::findExecutable(QStringLiteral("pkexec"));
    if (pkexec.isEmpty()) {
        return fail(-1,
                    QStringLiteral(
                        "pkexec is not available, so AFO Shield cannot ask "
                        "for administrator rights. Run this in a terminal "
                        "instead: ")
                        + command);
    }
    ProcResult r = runProcess(
        pkexec, {script, enabled ? QStringLiteral("yes")
                                 : QStringLiteral("no")},
        120000);
    // Re-read the setting from clamd.conf: success is the file
    // actually saying what was asked, not just exit 0.
    QJsonObject status = parseJsonObject(checkStatus());
    const QString now = status.value(QStringLiteral("prevention")).toString();
    const QString wanted = enabled ? QStringLiteral("yes")
                                   : QStringLiteral("no");
    out[QStringLiteral("command")] = command;
    out[QStringLiteral("exitCode")] = r.timedOut ? -2 : r.exitCode;
    out[QStringLiteral("prevention")] = now;
    out[QStringLiteral("ok")] = (r.exitCode == 0) && (now == wanted);
    out[QStringLiteral("message")] = r.timedOut
        ? QStringLiteral("The command timed out.")
        : (out[QStringLiteral("ok")].toBool()
               ? QString()
               : QStringLiteral("Could not change prevention mode: ")
                     + tailText(r.stdErr, 1000));
    return buildJson(out);
}

// --- Firewall ---------------------------------------------------------------

// The "firewall not installed" report, in the afo-firewall-status
// shape, so the Firewall panel can render the absence honestly.
static QJsonObject firewallNotInstalledObject(const QString &message)
{
    QJsonObject out;
    out[QStringLiteral("enabled")] = false;
    out[QStringLiteral("manager")] = QStringLiteral("none");
    QJsonObject fw;
    fw[QStringLiteral("installed")] = false;
    fw[QStringLiteral("active")] = false;
    fw[QStringLiteral("state")] = QStringLiteral("not installed");
    fw[QStringLiteral("defaultZone")] = QJsonValue::Null;
    fw[QStringLiteral("zoneTarget")] = QJsonValue::Null;
    fw[QStringLiteral("services")] = QJsonArray();
    fw[QStringLiteral("ports")] = QJsonArray();
    fw[QStringLiteral("error")] = message;
    out[QStringLiteral("firewalld")] = fw;
    QJsonObject nft;
    nft[QStringLiteral("installed")] = false;
    nft[QStringLiteral("rulesetLoaded")] = false;
    nft[QStringLiteral("afoTablePresent")] = false;
    nft[QStringLiteral("error")] = message;
    out[QStringLiteral("nftables")] = nft;
    QJsonObject services;
    services[QStringLiteral("afo-firewall")] = QStringLiteral("unknown");
    services[QStringLiteral("firewalld")] = QStringLiteral("unknown");
    services[QStringLiteral("nftables")] = QStringLiteral("unknown");
    out[QStringLiteral("services")] = services;
    out[QStringLiteral("configuredPolicy")] = QJsonValue::Null;
    out[QStringLiteral("configuredPolicyPath")] = QString();
    out[QStringLiteral("error")] = QJsonValue::Null;
    out[QStringLiteral("message")] = message;
    return out;
}

QString SecurityBackend::firewallStatusHelper()
{
    const QString override =
        QString::fromUtf8(qgetenv("AFO_FIREWALL_STATUS_HELPER"));
    if (!override.isEmpty())
        return override;
    const QString onPath = QStandardPaths::findExecutable(
        QStringLiteral("afo-firewall-status"));
    if (!onPath.isEmpty())
        return onPath;
    return QStringLiteral("/usr/libexec/afo-firewall-status");
}

QString SecurityBackend::firewallStatus()
{
    const QString helper = firewallStatusHelper();
    const QString missingMessage = QStringLiteral(
        "afo-firewall-status helper not found (AFO firewall not "
        "installed). Install the firewalld and nftables packages; "
        "see docs/security/FIREWALL.md.");
    if (!QFile::exists(helper))
        return buildJson(firewallNotInstalledObject(missingMessage));
    QStringList args;
    const QString ruleset =
        QString::fromUtf8(qgetenv("AFO_FIREWALL_RULESET"));
    if (!ruleset.isEmpty())
        args << QStringLiteral("--ruleset") << ruleset;
    ProcResult r = runProcess(helper, args, 30000);
    if (!r.started || r.timedOut || r.exitCode != 0) {
        QJsonObject out = firewallNotInstalledObject(
            QStringLiteral("afo-firewall-status could not report: ")
            + tailText(r.stdErr.isEmpty() ? r.stdOut : r.stdErr, 500));
        return buildJson(out);
    }
    QJsonObject parsed = parseJsonObject(r.stdOut);
    if (parsed.isEmpty()) {
        QJsonObject out = firewallNotInstalledObject(
            QStringLiteral("afo-firewall-status returned data that "
                           "could not be read as JSON."));
        return buildJson(out);
    }
    return QString::fromUtf8(
        QJsonDocument(parsed).toJson(QJsonDocument::Compact));
}

QString SecurityBackend::setFirewallEnabled(bool enabled)
{
    QJsonObject out;
    const QString unit = QStringLiteral("afo-firewall.service");
    const QString command = enabled
        ? QStringLiteral("pkexec systemctl start ") + unit
        : QStringLiteral("pkexec systemctl stop ") + unit;
    auto fail = [&](int code, const QString &message) {
        out[QStringLiteral("command")] = command;
        out[QStringLiteral("exitCode")] = code;
        out[QStringLiteral("enabled")] = false;
        out[QStringLiteral("ok")] = false;
        out[QStringLiteral("message")] = message;
        return buildJson(out);
    };
    if (!unitLoaded(unit)) {
        return fail(-1,
                    QStringLiteral(
                        "afo-firewall.service is not installed. On the "
                        "AFO image it ships with the firewall (see "
                        "docs/security/FIREWALL.md); the firewalld and "
                        "nftables packages must be installed first."));
    }
    const QString pkexec =
        QStandardPaths::findExecutable(QStringLiteral("pkexec"));
    if (pkexec.isEmpty()) {
        return fail(-1,
                    QStringLiteral(
                        "pkexec is not available, so AFO Shield cannot ask "
                        "for administrator rights. Run this in a terminal "
                        "instead: ")
                        + command);
    }
    ProcResult r = runProcess(
        pkexec,
        {QStringLiteral("systemctl"), enabled ? QStringLiteral("start")
                                             : QStringLiteral("stop"),
         unit},
        120000);
    // Re-query the live state: success is the firewall actually
    // being in the requested state, not just exit 0.
    const bool nowEnabled =
        parseJsonObject(firewallStatus())
            .value(QStringLiteral("enabled"))
            .toBool();
    out[QStringLiteral("command")] = command;
    out[QStringLiteral("exitCode")] = r.timedOut ? -2 : r.exitCode;
    out[QStringLiteral("enabled")] = nowEnabled;
    out[QStringLiteral("ok")] =
        (r.exitCode == 0) && (enabled ? nowEnabled : !nowEnabled);
    out[QStringLiteral("message")] = r.timedOut
        ? QStringLiteral("The command timed out.")
        : (out[QStringLiteral("ok")].toBool()
               ? QString()
               : QStringLiteral("systemctl reported: ")
                     + tailText(r.stdErr, 1000));
    return buildJson(out);
}
