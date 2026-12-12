// StoreBackend.cpp — see StoreBackend.h for the contract.
#include "StoreBackend.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>

namespace {

QString buildJson(const QJsonObject &obj)
{
    return QString::fromUtf8(QJsonDocument(obj).toJson(QJsonDocument::Compact));
}

} // namespace

StoreBackend::StoreBackend(QObject *parent) : QObject(parent)
{
}

bool StoreBackend::validDebName(const QString &name)
{
    // Debian binary package names: lowercase letters, digits, +, -, .
    static const QRegularExpression re(QStringLiteral("^[a-z0-9][a-z0-9+.-]*$"));
    return re.match(name).hasMatch();
}

bool StoreBackend::validFlatpakId(const QString &id)
{
    // Reverse-domain application IDs, e.g. com.vscodium.codium
    static const QRegularExpression re(
        QStringLiteral("^[A-Za-z0-9]+(\\.[A-Za-z0-9_-]+)+$"));
    return re.match(id).hasMatch();
}

bool StoreBackend::validSnapName(const QString &name)
{
    // Snap names: lowercase letters, digits and hyphens only,
    // e.g. telegram-desktop
    static const QRegularExpression re(QStringLiteral("^[a-z0-9][a-z0-9-]*$"));
    return re.match(name).hasMatch();
}

QString StoreBackend::flatpakExecutable()
{
    return QStandardPaths::findExecutable(QStringLiteral("flatpak"));
}

QString StoreBackend::snapExecutable()
{
    return QStandardPaths::findExecutable(QStringLiteral("snap"));
}

QStringList StoreBackend::remoteNames(const QString &flatpak)
{
    QStringList names;
    ProcResult r = runProcess(flatpak,
                              {QStringLiteral("remote-list"),
                               QStringLiteral("--columns=name")},
                              10000);
    if (!r.started || r.timedOut || r.exitCode != 0)
        return names;
    for (const QString &line : r.stdOut.split(QLatin1Char('\n'))) {
        const QString name = line.trimmed();
        if (!name.isEmpty())
            names << name;
    }
    return names;
}

bool StoreBackend::flathubConfigured(const QString &flatpak)
{
    return remoteNames(flatpak).contains(QLatin1String("flathub"));
}

QString StoreBackend::tailText(const QString &text, int maxChars)
{
    if (text.size() <= maxChars)
        return text;
    return QStringLiteral("…(output truncated)…\n")
        + text.right(maxChars);
}

StoreBackend::ProcResult StoreBackend::runProcess(const QString &program,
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

QString StoreBackend::checkStatus(const QString &package,
                                  const QString &source,
                                  const QString &flatpakId)
{
    QJsonObject out;
    if (source == QLatin1String("Flatpak")) {
        if (!validFlatpakId(flatpakId)) {
            out[QStringLiteral("installed")] = false;
            out[QStringLiteral("version")] = QString();
            out[QStringLiteral("state")] = QStringLiteral("unknown");
            out[QStringLiteral("message")] =
                QStringLiteral("Invalid Flatpak application ID in catalogue: ")
                + flatpakId;
            return buildJson(out);
        }
        const QString flatpak =
            QStandardPaths::findExecutable(QStringLiteral("flatpak"));
        if (flatpak.isEmpty()) {
            out[QStringLiteral("installed")] = false;
            out[QStringLiteral("version")] = QString();
            out[QStringLiteral("state")] = QStringLiteral("unknown");
            out[QStringLiteral("message")] =
                QStringLiteral("flatpak is not installed, so Flatpak state cannot be checked.");
            return buildJson(out);
        }
        ProcResult r = runProcess(flatpak, {QStringLiteral("info"), flatpakId}, 30000);
        if (!r.started || r.timedOut) {
            out[QStringLiteral("installed")] = false;
            out[QStringLiteral("version")] = QString();
            out[QStringLiteral("state")] = QStringLiteral("unknown");
            out[QStringLiteral("message")] =
                QStringLiteral("flatpak info did not complete: ") + r.stdErr;
            return buildJson(out);
        }
        if (r.exitCode == 0) {
            QString version;
            for (const QString &line : r.stdOut.split(QLatin1Char('\n'))) {
                // Real `flatpak info` indents its fields
                // ("     Version: 24.12.3"), so trim before matching.
                const QString trimmed = line.trimmed();
                if (trimmed.startsWith(QLatin1String("Version:"))) {
                    version = trimmed.mid(8).trimmed();
                    break;
                }
            }
            out[QStringLiteral("installed")] = true;
            out[QStringLiteral("version")] = version;
            out[QStringLiteral("state")] = QStringLiteral("installed");
            out[QStringLiteral("message")] = QString();
            return buildJson(out);
        }
        out[QStringLiteral("installed")] = false;
        out[QStringLiteral("version")] = QString();
        out[QStringLiteral("state")] = QStringLiteral("not-installed");
        out[QStringLiteral("message")] = QString();
        return buildJson(out);
    }

    // Snap path.
    if (source == QLatin1String("Snap")) {
        if (!validSnapName(package)) {
            out[QStringLiteral("installed")] = false;
            out[QStringLiteral("version")] = QString();
            out[QStringLiteral("state")] = QStringLiteral("unknown");
            out[QStringLiteral("message")] =
                QStringLiteral("Invalid snap name in catalogue: ") + package;
            return buildJson(out);
        }
        const QString snap = snapExecutable();
        if (snap.isEmpty()) {
            out[QStringLiteral("installed")] = false;
            out[QStringLiteral("version")] = QString();
            out[QStringLiteral("state")] = QStringLiteral("unknown");
            out[QStringLiteral("message")] =
                QStringLiteral("snapd is not installed, so Snap state cannot "
                               "be checked. Install the snapd package first.");
            return buildJson(out);
        }
        ProcResult r = runProcess(snap,
                                  {QStringLiteral("list"), package}, 30000);
        if (!r.started || r.timedOut) {
            out[QStringLiteral("installed")] = false;
            out[QStringLiteral("version")] = QString();
            out[QStringLiteral("state")] = QStringLiteral("unknown");
            out[QStringLiteral("message")] =
                QStringLiteral("snap list did not complete: ") + r.stdErr;
            return buildJson(out);
        }
        if (r.exitCode != 0) {
            // `snap list <name>` exits non-zero both when the snap is
            // not installed and when snapd is not running; tell the
            // two apart from the error text.
            const QString err = r.stdErr;
            if (err.contains(QLatin1String("cannot communicate"))
                || err.contains(QLatin1String("connection refused"))
                || err.contains(QLatin1String("snapd is not running"))) {
                out[QStringLiteral("installed")] = false;
                out[QStringLiteral("version")] = QString();
                out[QStringLiteral("state")] = QStringLiteral("unknown");
                out[QStringLiteral("message")] =
                    QStringLiteral("snapd is installed but not running, so "
                                   "Snap state cannot be checked.");
                return buildJson(out);
            }
            out[QStringLiteral("installed")] = false;
            out[QStringLiteral("version")] = QString();
            out[QStringLiteral("state")] = QStringLiteral("not-installed");
            out[QStringLiteral("message")] = QString();
            return buildJson(out);
        }
        // `snap list <name>` prints a header line, then one line:
        // Name  Version  Rev  Tracking  Publisher  Notes
        QString version;
        const QStringList lines = r.stdOut.split(QLatin1Char('\n'),
                                                 Qt::SkipEmptyParts);
        if (lines.size() >= 2) {
            const QStringList fields =
                lines.at(1).split(QRegularExpression(QStringLiteral("\\s+")),
                                  Qt::SkipEmptyParts);
            if (fields.size() >= 2)
                version = fields.at(1);
        }
        out[QStringLiteral("installed")] = true;
        out[QStringLiteral("version")] = version;
        out[QStringLiteral("state")] = QStringLiteral("installed");
        out[QStringLiteral("message")] = QString();
        return buildJson(out);
    }

    // Debian path (default).
    if (!validDebName(package)) {
        out[QStringLiteral("installed")] = false;
        out[QStringLiteral("version")] = QString();
        out[QStringLiteral("state")] = QStringLiteral("unknown");
        out[QStringLiteral("message")] =
            QStringLiteral("Invalid Debian package name in catalogue: ") + package;
        return buildJson(out);
    }
    ProcResult r = runProcess(
        QStringLiteral("dpkg-query"),
        {QStringLiteral("-W"),
         QStringLiteral("-f=${Status}\t${Version}"), package},
        30000);
    if (!r.started || r.timedOut) {
        out[QStringLiteral("installed")] = false;
        out[QStringLiteral("version")] = QString();
        out[QStringLiteral("state")] = QStringLiteral("unknown");
        out[QStringLiteral("message")] =
            QStringLiteral("dpkg-query did not complete: ") + r.stdErr;
        return buildJson(out);
    }
    // dpkg-query exits non-zero when the package is not known at all.
    if (r.exitCode != 0) {
        out[QStringLiteral("installed")] = false;
        out[QStringLiteral("version")] = QString();
        out[QStringLiteral("state")] = QStringLiteral("not-installed");
        out[QStringLiteral("message")] = QString();
        return buildJson(out);
    }
    const QStringList parts = r.stdOut.trimmed().split(QLatin1Char('\t'));
    const bool installed = !parts.isEmpty()
        && parts.first().trimmed() == QLatin1String("install ok installed");
    out[QStringLiteral("installed")] = installed;
    out[QStringLiteral("version")] =
        (parts.size() > 1) ? parts.at(1).trimmed() : QString();
    out[QStringLiteral("state")] =
        installed ? QStringLiteral("installed") : QStringLiteral("not-installed");
    out[QStringLiteral("message")] = QString();
    return buildJson(out);
}

QString StoreBackend::runAction(const QString &action,
                                const QString &package,
                                const QString &source,
                                const QString &flatpakId)
{
    QJsonObject out;
    auto fail = [&](const QString &command, int code, const QString &message) {
        out[QStringLiteral("command")] = command;
        out[QStringLiteral("exitCode")] = code;
        out[QStringLiteral("stdout")] = QString();
        out[QStringLiteral("stderr")] = QString();
        out[QStringLiteral("installed")] = false;
        out[QStringLiteral("ok")] = false;
        out[QStringLiteral("message")] = message;
        return buildJson(out);
    };

    if (action != QLatin1String("install") && action != QLatin1String("remove")) {
        return fail(QString(), -1,
                    QStringLiteral("Unknown action (expected install or remove): ")
                        + action);
    }
    const bool installing = (action == QLatin1String("install"));

    if (source == QLatin1String("Flatpak")) {
        if (!validFlatpakId(flatpakId))
            return fail(QString(), -1,
                        QStringLiteral("Invalid Flatpak application ID in catalogue: ")
                            + flatpakId);
        const QString flatpak =
            QStandardPaths::findExecutable(QStringLiteral("flatpak"));
        const QString command = installing
            ? QStringLiteral("flatpak install -y flathub ") + flatpakId
            : QStringLiteral("flatpak uninstall -y ") + flatpakId;
        if (flatpak.isEmpty()) {
            return fail(command, -1,
                        QStringLiteral("flatpak is not installed. Install it first "
                                       "(Debian package: flatpak), then run: ")
                            + command);
        }
        if (installing && !flathubConfigured(flatpak)) {
            // Refuse up front with the exact fix instead of letting
            // `flatpak install` fail on the missing remote.
            return fail(command, -1,
                        QStringLiteral("Flathub is not configured, so this "
                                       "Flatpak cannot be installed. Add the "
                                       "Flathub remote first (Store: Add Flathub), "
                                       "then run: ")
                            + command);
        }
        const QStringList args = installing
            ? QStringList{QStringLiteral("install"), QStringLiteral("-y"),
                          QStringLiteral("flathub"), flatpakId}
            : QStringList{QStringLiteral("uninstall"), QStringLiteral("-y"),
                          flatpakId};
        ProcResult r = runProcess(flatpak, args, 600000);
        QString statusJson = checkStatus(package, source, flatpakId);
        bool installedAfter = false;
        QJsonDocument doc = QJsonDocument::fromJson(statusJson.toUtf8());
        if (doc.isObject())
            installedAfter = doc.object().value(QStringLiteral("installed")).toBool();
        out[QStringLiteral("command")] = command;
        out[QStringLiteral("exitCode")] = r.timedOut ? -2 : r.exitCode;
        out[QStringLiteral("stdout")] = tailText(r.stdOut, 4000);
        out[QStringLiteral("stderr")] = tailText(r.stdErr, 4000);
        out[QStringLiteral("installed")] = installedAfter;
        out[QStringLiteral("ok")] = (r.exitCode == 0)
            && (installing ? installedAfter : !installedAfter);
        out[QStringLiteral("message")] = r.timedOut
            ? QStringLiteral("The command timed out after 10 minutes.")
            : QString();
        return buildJson(out);
    }

    // Snap path. Installs/removals run as root through pkexec, the
    // same escalation the Debian path uses, and the state is
    // re-queried afterwards exactly like the other sources.
    if (source == QLatin1String("Snap")) {
        if (!validSnapName(package))
            return fail(QString(), -1,
                        QStringLiteral("Invalid snap name in catalogue: ")
                            + package);
        const QString snap = snapExecutable();
        const QString command = installing
            ? QStringLiteral("pkexec snap install ") + package
            : QStringLiteral("pkexec snap remove ") + package;
        if (snap.isEmpty()) {
            return fail(command, -1,
                        QStringLiteral("snapd is not installed. Install the "
                                       "snapd package (Debian) first, then run: ")
                            + command);
        }
        const QString pkexec =
            QStandardPaths::findExecutable(QStringLiteral("pkexec"));
        if (pkexec.isEmpty()) {
            QString statusJson = checkStatus(package, source, flatpakId);
            bool installedNow = false;
            QJsonDocument doc = QJsonDocument::fromJson(statusJson.toUtf8());
            if (doc.isObject())
                installedNow = doc.object().value(QStringLiteral("installed")).toBool();
            out[QStringLiteral("command")] = command;
            out[QStringLiteral("exitCode")] = -1;
            out[QStringLiteral("stdout")] = QString();
            out[QStringLiteral("stderr")] = QString();
            out[QStringLiteral("installed")] = installedNow;
            out[QStringLiteral("ok")] = false;
            out[QStringLiteral("message")] =
                QStringLiteral("pkexec is not available, so the store cannot ask for "
                               "administrator rights. Run this in a terminal instead: ")
                + command;
            return buildJson(out);
        }
        const QStringList args = installing
            ? QStringList{QStringLiteral("snap"), QStringLiteral("install"),
                          package}
            : QStringList{QStringLiteral("snap"), QStringLiteral("remove"),
                          package};
        ProcResult r = runProcess(pkexec, args, 600000);
        QString statusJson = checkStatus(package, source, flatpakId);
        bool installedAfter = false;
        QJsonDocument doc = QJsonDocument::fromJson(statusJson.toUtf8());
        if (doc.isObject())
            installedAfter = doc.object().value(QStringLiteral("installed")).toBool();
        out[QStringLiteral("command")] = command;
        out[QStringLiteral("exitCode")] = r.timedOut ? -2 : r.exitCode;
        out[QStringLiteral("stdout")] = tailText(r.stdOut, 4000);
        out[QStringLiteral("stderr")] = tailText(r.stdErr, 4000);
        out[QStringLiteral("installed")] = installedAfter;
        out[QStringLiteral("ok")] = (r.exitCode == 0)
            && (installing ? installedAfter : !installedAfter);
        out[QStringLiteral("message")] = r.timedOut
            ? QStringLiteral("The command timed out after 10 minutes.")
            : QString();
        return buildJson(out);
    }

    // Debian path.
    if (!validDebName(package))
        return fail(QString(), -1,
                    QStringLiteral("Invalid Debian package name in catalogue: ")
                        + package);
    const QString command = installing
        ? QStringLiteral("pkexec apt install -y ") + package
        : QStringLiteral("pkexec apt remove -y ") + package;
    const QString pkexec =
        QStandardPaths::findExecutable(QStringLiteral("pkexec"));
    if (pkexec.isEmpty()) {
        // Do not guess another escalation path: show the exact command.
        QString statusJson = checkStatus(package, source, flatpakId);
        bool installedNow = false;
        QJsonDocument doc = QJsonDocument::fromJson(statusJson.toUtf8());
        if (doc.isObject())
            installedNow = doc.object().value(QStringLiteral("installed")).toBool();
        out[QStringLiteral("command")] = command;
        out[QStringLiteral("exitCode")] = -1;
        out[QStringLiteral("stdout")] = QString();
        out[QStringLiteral("stderr")] = QString();
        out[QStringLiteral("installed")] = installedNow;
        out[QStringLiteral("ok")] = false;
        out[QStringLiteral("message")] =
            QStringLiteral("pkexec is not available, so the store cannot ask for "
                           "administrator rights. Run this in a terminal instead: ")
            + command;
        return buildJson(out);
    }
    const QStringList args = installing
        ? QStringList{QStringLiteral("apt"), QStringLiteral("install"),
                      QStringLiteral("-y"), package}
        : QStringList{QStringLiteral("apt"), QStringLiteral("remove"),
                      QStringLiteral("-y"), package};
    ProcResult r = runProcess(pkexec, args, 600000);
    QString statusJson = checkStatus(package, source, flatpakId);
    bool installedAfter = false;
    QJsonDocument doc = QJsonDocument::fromJson(statusJson.toUtf8());
    if (doc.isObject())
        installedAfter = doc.object().value(QStringLiteral("installed")).toBool();
    out[QStringLiteral("command")] = command;
    out[QStringLiteral("exitCode")] = r.timedOut ? -2 : r.exitCode;
    out[QStringLiteral("stdout")] = tailText(r.stdOut, 4000);
    out[QStringLiteral("stderr")] = tailText(r.stdErr, 4000);
    out[QStringLiteral("installed")] = installedAfter;
    out[QStringLiteral("ok")] = (r.exitCode == 0)
        && (installing ? installedAfter : !installedAfter);
    out[QStringLiteral("message")] = r.timedOut
        ? QStringLiteral("The command timed out after 10 minutes.")
        : QString();
    return buildJson(out);
}

QString StoreBackend::checkFlathub()
{
    QJsonObject out;
    const QString flatpak = flatpakExecutable();
    out[QStringLiteral("flatpakInstalled")] = !flatpak.isEmpty();
    if (flatpak.isEmpty()) {
        out[QStringLiteral("flathubConfigured")] = false;
        out[QStringLiteral("remotes")] = QJsonArray();
        out[QStringLiteral("message")] =
            QStringLiteral("Flatpak is not installed.");
        return buildJson(out);
    }
    const QStringList remotes = remoteNames(flatpak);
    QJsonArray remoteArray;
    for (const QString &name : remotes)
        remoteArray.append(name);
    const bool configured = remotes.contains(QLatin1String("flathub"));
    out[QStringLiteral("flathubConfigured")] = configured;
    out[QStringLiteral("remotes")] = remoteArray;
    out[QStringLiteral("message")] = configured
        ? QStringLiteral("Flathub is configured.")
        : QStringLiteral("Flathub is not configured. Add it to install "
                         "Flatpak apps.");
    return buildJson(out);
}

QString StoreBackend::addFlathub()
{
    QJsonObject out;
    const QString command = QStringLiteral("pkexec flatpak remote-add "
                                           "--if-not-exists flathub ")
        + flathubRepoUrl();
    auto fail = [&](int code, const QString &message) {
        out[QStringLiteral("command")] = command;
        out[QStringLiteral("exitCode")] = code;
        out[QStringLiteral("stdout")] = QString();
        out[QStringLiteral("stderr")] = QString();
        out[QStringLiteral("ok")] = false;
        out[QStringLiteral("message")] = message;
        return buildJson(out);
    };

    const QString flatpak = flatpakExecutable();
    if (flatpak.isEmpty()) {
        return fail(-1,
                    QStringLiteral("Flatpak is not installed. Install the "
                                   "flatpak package (Debian) first."));
    }
    if (flathubConfigured(flatpak)) {
        out[QStringLiteral("command")] = command;
        out[QStringLiteral("exitCode")] = 0;
        out[QStringLiteral("stdout")] = QString();
        out[QStringLiteral("stderr")] = QString();
        out[QStringLiteral("ok")] = true;
        out[QStringLiteral("message")] =
            QStringLiteral("Flathub is already configured.");
        return buildJson(out);
    }
    const QString pkexec =
        QStandardPaths::findExecutable(QStringLiteral("pkexec"));
    if (pkexec.isEmpty()) {
        return fail(-1,
                    QStringLiteral("pkexec is not available, so the store "
                                   "cannot ask for administrator rights. Run "
                                   "this in a terminal instead: ")
                        + command);
    }
    ProcResult r = runProcess(pkexec,
                              {QStringLiteral("flatpak"),
                               QStringLiteral("remote-add"),
                               QStringLiteral("--if-not-exists"),
                               QStringLiteral("flathub"), flathubRepoUrl()},
                              60000);
    const bool ok = (r.exitCode == 0) && flathubConfigured(flatpak);
    out[QStringLiteral("command")] = command;
    out[QStringLiteral("exitCode")] = r.timedOut ? -2 : r.exitCode;
    out[QStringLiteral("stdout")] = tailText(r.stdOut, 4000);
    out[QStringLiteral("stderr")] = tailText(r.stdErr, 4000);
    out[QStringLiteral("ok")] = ok;
    out[QStringLiteral("message")] = ok
        ? QStringLiteral("Flathub added.")
        : (r.timedOut
               ? QStringLiteral("Adding Flathub timed out.")
               : QStringLiteral("Could not add Flathub: ")
                     + r.stdErr.trimmed());
    return buildJson(out);
}

QString StoreBackend::checkSnapd()
{
    QJsonObject out;
    const QString snap = snapExecutable();
    out[QStringLiteral("snapInstalled")] = !snap.isEmpty();
    if (snap.isEmpty()) {
        out[QStringLiteral("snapdResponding")] = false;
        out[QStringLiteral("message")] =
            QStringLiteral("snapd is not installed. Install the snapd "
                           "package (Debian) to enable Snap apps.");
        return buildJson(out);
    }
    ProcResult r = runProcess(snap, {QStringLiteral("version")}, 10000);
    const bool responding = r.started && !r.timedOut && r.exitCode == 0;
    out[QStringLiteral("snapdResponding")] = responding;
    out[QStringLiteral("message")] = responding
        ? QStringLiteral("Snap is ready.")
        : QStringLiteral("snapd is installed but not responding. The snapd "
                         "service may not be running.");
    return buildJson(out);
}
