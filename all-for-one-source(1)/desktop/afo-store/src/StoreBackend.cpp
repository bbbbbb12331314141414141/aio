// StoreBackend.cpp — see StoreBackend.h for the contract.
#include "StoreBackend.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QElapsedTimer>
#include <QProcess>
#include <QTimer>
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

StoreBackend::~StoreBackend()
{
    // An async task's QProcess is a child and dies with us; the
    // flatpak/apt transaction it started is owned by the system
    // helper / dpkg, not by this window.
    if (m_timer)
        m_timer->stop();
    if (m_proc && m_proc->state() != QProcess::NotRunning)
        m_proc->kill();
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
    // --system: the scope installs use (the image registers the
    // flathub remote system-wide). A user-only remote must not
    // pass this check and then fail the system install.
    ProcResult r = runProcess(flatpak,
                              {QStringLiteral("remote-list"),
                               QStringLiteral("--system"),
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
    // No terminal is attached: prompts must fail/EOF, never hang
    // waiting for input nobody can type.
    proc.setStandardInputFile(QProcess::nullDevice());
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(QStringLiteral("DEBIAN_FRONTEND"),
               QStringLiteral("noninteractive"));
    proc.setProcessEnvironment(env);
    proc.start();
    if (!proc.waitForStarted(10000)) {
        result.stdErr = proc.errorString();
        return result;
    }
    result.started = true;
    // Drain output while waiting and keep only the tail, so a
    // verbose download cannot grow memory without bound (a live
    // session's RAM is also its disk).
    const int kCap = 256 * 1024;
    QByteArray out;
    QByteArray err;
    auto drain = [&]() {
        out += proc.readAllStandardOutput();
        if (out.size() > kCap)
            out = out.right(kCap);
        err += proc.readAllStandardError();
        if (err.size() > kCap)
            err = err.right(kCap);
    };
    QElapsedTimer clock;
    clock.start();
    while (!proc.waitForFinished(100)) {
        drain();
        if (proc.state() == QProcess::NotRunning)
            break;
        if (clock.elapsed() > timeoutMs) {
            result.timedOut = true;
            proc.kill();
            proc.waitForFinished(5000);
            break;
        }
    }
    drain();
    result.crashed = proc.exitStatus() == QProcess::CrashExit;
    result.exitCode = proc.exitCode();
    result.stdOut = QString::fromUtf8(out);
    result.stdErr = QString::fromUtf8(err);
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

bool StoreBackend::currentInstalled(const QString &package,
                                    const QString &source,
                                    const QString &flatpakId)
{
    QJsonDocument doc =
        QJsonDocument::fromJson(checkStatus(package, source, flatpakId).toUtf8());
    return doc.isObject()
        && doc.object().value(QStringLiteral("installed")).toBool();
}

QString StoreBackend::failureMessage(const TaskSpec &spec,
                                     const ProcResult &result,
                                     bool /*installedAfter*/)
{
    if (result.timedOut) {
        return QStringLiteral("The command timed out after %1 minutes and "
                              "was stopped. Nothing was confirmed installed; "
                              "check the network connection and try again.")
            .arg(spec.timeoutMs / 60000);
    }
    if (!result.started) {
        return QStringLiteral("Could not start the command: ")
            + result.stdErr.trimmed()
            + QStringLiteral(" Run this in a terminal instead: ")
            + spec.command;
    }
    if (result.crashed) {
        return QStringLiteral("The command crashed (exit code %1). "
                              "Run this in a terminal to see the full "
                              "output: %2")
            .arg(result.exitCode)
            .arg(spec.command);
    }
    if (result.exitCode != 0) {
        // Surface the command's own last error line so the UI shows
        // a reason (no network, approval denied, no space, ...)
        // instead of a bare exit code.
        QString detail;
        const QStringList lines =
            (result.stdErr.trimmed().isEmpty() ? result.stdOut
                                               : result.stdErr)
                .split(QLatin1Char('\n'), Qt::SkipEmptyParts);
        if (!lines.isEmpty())
            detail = lines.last().trimmed().left(300);
        QString message =
            QStringLiteral("Command failed (exit code %1).").arg(result.exitCode);
        if (!detail.isEmpty())
            message += QLatin1Char(' ') + detail;
        if (spec.source == QLatin1String("Flatpak")) {
            message += QStringLiteral(
                " Check the network connection, the administrator "
                "approval prompt, and free space — a live session "
                "installs into memory, so large apps can run out of "
                "room and are lost on reboot anyway; install AFO "
                "first for apps you want to keep.");
        } else {
            message += QStringLiteral(
                " Check the network connection and the administrator "
                "approval prompt, then try again.");
        }
        return message;
    }
    // Exit 0 but the re-query disagrees with the requested end state.
    if (spec.kind == QLatin1String("addFlathub")) {
        return QStringLiteral(
            "The command finished but the flathub system remote is "
            "still not configured.");
    }
    return spec.installing
        ? QStringLiteral("The command finished but the app is still "
                         "not installed.")
        : QStringLiteral("The command finished but the app is still "
                         "installed.");
}

bool StoreBackend::prepareAction(const QString &action,
                                 const QString &package,
                                 const QString &source,
                                 const QString &flatpakId, TaskSpec &spec,
                                 QString &immediateJson)
{
    QJsonObject out;
    auto fail = [&](const QString &command, int code, const QString &message) {
        out[QStringLiteral("command")] = command;
        out[QStringLiteral("exitCode")] = code;
        out[QStringLiteral("stdout")] = QString();
        out[QStringLiteral("stderr")] = QString();
        out[QStringLiteral("installed")] =
            currentInstalled(package, source, flatpakId);
        out[QStringLiteral("ok")] = false;
        out[QStringLiteral("message")] = message;
        immediateJson = buildJson(out);
        return false;
    };

    if (action != QLatin1String("install") && action != QLatin1String("remove")) {
        return fail(QString(), -1,
                    QStringLiteral("Unknown action (expected install or remove): ")
                        + action);
    }
    const bool installing = (action == QLatin1String("install"));
    spec.kind = QStringLiteral("action");
    spec.action = action;
    spec.package = package;
    spec.source = source;
    spec.flatpakId = flatpakId;
    spec.installing = installing;
    spec.timeoutMs = 600000;

    if (source == QLatin1String("Flatpak")) {
        if (!validFlatpakId(flatpakId))
            return fail(QString(), -1,
                        QStringLiteral("Invalid Flatpak application ID in catalogue: ")
                            + flatpakId);
        const QString flatpak = flatpakExecutable();
        // System-wide, matching the image's system flathub remote.
        // --noninteractive + -y: never wait on a prompt nobody can
        // answer (stdin is /dev/null as well, see runProcess).
        spec.command = installing
            ? QStringLiteral("flatpak install --system -y --noninteractive flathub ")
                  + flatpakId
            : QStringLiteral("flatpak uninstall --system -y --noninteractive ")
                  + flatpakId;
        if (flatpak.isEmpty()) {
            return fail(spec.command, -1,
                        QStringLiteral("flatpak is not installed. Install it first "
                                       "(Debian package: flatpak), then run: ")
                            + spec.command);
        }
        if (installing && !flathubConfigured(flatpak)) {
            // Refuse up front with the exact fix instead of letting
            // `flatpak install` fail on the missing remote.
            return fail(spec.command, -1,
                        QStringLiteral("Flathub is not configured, so this "
                                       "Flatpak cannot be installed. Add the "
                                       "Flathub remote first (Store: Add Flathub), "
                                       "then run: ")
                            + spec.command);
        }
        spec.program = flatpak;
        spec.args = installing
            ? QStringList{QStringLiteral("install"), QStringLiteral("--system"),
                          QStringLiteral("-y"),
                          QStringLiteral("--noninteractive"),
                          QStringLiteral("flathub"), flatpakId}
            : QStringList{QStringLiteral("uninstall"), QStringLiteral("--system"),
                          QStringLiteral("-y"),
                          QStringLiteral("--noninteractive"), flatpakId};
        return true;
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
        spec.command = installing
            ? QStringLiteral("pkexec snap install ") + package
            : QStringLiteral("pkexec snap remove ") + package;
        if (snap.isEmpty()) {
            return fail(spec.command, -1,
                        QStringLiteral("snapd is not installed. Install the "
                                       "snapd package (Debian) first, then run: ")
                            + spec.command);
        }
        const QString pkexec =
            QStandardPaths::findExecutable(QStringLiteral("pkexec"));
        if (pkexec.isEmpty()) {
            return fail(spec.command, -1,
                        QStringLiteral("pkexec is not available, so the store cannot ask for "
                                       "administrator rights. Run this in a terminal instead: ")
                            + spec.command);
        }
        spec.program = pkexec;
        spec.args = installing
            ? QStringList{QStringLiteral("snap"), QStringLiteral("install"),
                          package}
            : QStringList{QStringLiteral("snap"), QStringLiteral("remove"),
                          package};
        return true;
    }

    // Debian path.
    if (!validDebName(package))
        return fail(QString(), -1,
                    QStringLiteral("Invalid Debian package name in catalogue: ")
                        + package);
    spec.command = installing
        ? QStringLiteral("pkexec apt install -y ") + package
        : QStringLiteral("pkexec apt remove -y ") + package;
    const QString pkexec =
        QStandardPaths::findExecutable(QStringLiteral("pkexec"));
    if (pkexec.isEmpty()) {
        // Do not guess another escalation path: show the exact command.
        return fail(spec.command, -1,
                    QStringLiteral("pkexec is not available, so the store cannot ask for "
                                   "administrator rights. Run this in a terminal instead: ")
                        + spec.command);
    }
    spec.program = pkexec;
    spec.args = installing
        ? QStringList{QStringLiteral("apt"), QStringLiteral("install"),
                      QStringLiteral("-y"), package}
        : QStringList{QStringLiteral("apt"), QStringLiteral("remove"),
                      QStringLiteral("-y"), package};
    return true;
}

bool StoreBackend::prepareAddFlathub(TaskSpec &spec, QString &immediateJson)
{
    QJsonObject out;
    spec.kind = QStringLiteral("addFlathub");
    spec.source = QStringLiteral("Flatpak");
    spec.timeoutMs = 60000;
    spec.command = QStringLiteral("pkexec flatpak remote-add --system "
                                  "--if-not-exists flathub ")
        + flathubRepoUrl();
    auto fail = [&](int code, const QString &message) {
        out[QStringLiteral("command")] = spec.command;
        out[QStringLiteral("exitCode")] = code;
        out[QStringLiteral("stdout")] = QString();
        out[QStringLiteral("stderr")] = QString();
        out[QStringLiteral("ok")] = false;
        out[QStringLiteral("message")] = message;
        immediateJson = buildJson(out);
        return false;
    };

    const QString flatpak = flatpakExecutable();
    if (flatpak.isEmpty()) {
        return fail(-1,
                    QStringLiteral("Flatpak is not installed. Install the "
                                   "flatpak package (Debian) first."));
    }
    if (flathubConfigured(flatpak)) {
        out[QStringLiteral("command")] = spec.command;
        out[QStringLiteral("exitCode")] = 0;
        out[QStringLiteral("stdout")] = QString();
        out[QStringLiteral("stderr")] = QString();
        out[QStringLiteral("ok")] = true;
        out[QStringLiteral("message")] =
            QStringLiteral("Flathub is already configured.");
        immediateJson = buildJson(out);
        return false;
    }
    const QString pkexec =
        QStandardPaths::findExecutable(QStringLiteral("pkexec"));
    if (pkexec.isEmpty()) {
        return fail(-1,
                    QStringLiteral("pkexec is not available, so the store "
                                   "cannot ask for administrator rights. Run "
                                   "this in a terminal instead: ")
                        + spec.command);
    }
    spec.program = pkexec;
    spec.args = {QStringLiteral("flatpak"), QStringLiteral("remote-add"),
                 QStringLiteral("--system"),
                 QStringLiteral("--if-not-exists"),
                 QStringLiteral("flathub"), flathubRepoUrl()};
    return true;
}

QString StoreBackend::finishTask(const TaskSpec &spec,
                                 const ProcResult &result)
{
    QJsonObject out;
    out[QStringLiteral("command")] = spec.command;
    out[QStringLiteral("exitCode")] = result.timedOut ? -2 : result.exitCode;
    out[QStringLiteral("stdout")] = tailText(result.stdOut, 4000);
    out[QStringLiteral("stderr")] = tailText(result.stdErr, 4000);

    if (spec.kind == QLatin1String("addFlathub")) {
        const QString flatpak = flatpakExecutable();
        const bool ok = result.started && !result.timedOut
            && result.exitCode == 0 && !flatpak.isEmpty()
            && flathubConfigured(flatpak);
        out[QStringLiteral("ok")] = ok;
        out[QStringLiteral("message")] =
            ok ? QStringLiteral("Flathub added.")
               : failureMessage(spec, result, false);
        return buildJson(out);
    }

    const bool installedAfter =
        currentInstalled(spec.package, spec.source, spec.flatpakId);
    const bool ok = result.started && !result.timedOut
        && result.exitCode == 0
        && (spec.installing ? installedAfter : !installedAfter);
    out[QStringLiteral("installed")] = installedAfter;
    out[QStringLiteral("ok")] = ok;
    out[QStringLiteral("message")] =
        ok ? QString() : failureMessage(spec, result, installedAfter);
    return buildJson(out);
}

QString StoreBackend::runAction(const QString &action,
                                const QString &package,
                                const QString &source,
                                const QString &flatpakId)
{
    TaskSpec spec;
    QString immediateJson;
    if (!prepareAction(action, package, source, flatpakId, spec,
                       immediateJson))
        return immediateJson;
    return finishTask(spec, runProcess(spec.program, spec.args,
                                       spec.timeoutMs));
}

QString StoreBackend::addFlathub()
{
    TaskSpec spec;
    QString immediateJson;
    if (!prepareAddFlathub(spec, immediateJson))
        return immediateJson;
    return finishTask(spec, runProcess(spec.program, spec.args,
                                       spec.timeoutMs));
}

// --- Asynchronous tasks (the UI path) ---------------------------------
//
// The command runs in a QProcess owned by the backend; output is
// drained as it arrives (capped, only the tail is kept) and the
// result JSON is emitted via taskFinished(). The GUI thread only
// does the fast pre-checks in prepare*() and the state re-query in
// finishTask(), never the download itself.

void StoreBackend::setBusy(bool busy)
{
    if (m_busy == busy)
        return;
    m_busy = busy;
    emit busyChanged();
}

bool StoreBackend::startAction(const QString &action,
                               const QString &package,
                               const QString &source,
                               const QString &flatpakId)
{
    if (m_busy)
        return false;
    TaskSpec spec;
    QString immediateJson;
    if (!prepareAction(action, package, source, flatpakId, spec,
                       immediateJson)) {
        // Up-front refusal: deliver through the same signal, queued
        // so the caller has finished setting up its pending state.
        QMetaObject::invokeMethod(
            this,
            [this, immediateJson]() {
                emit taskFinished(QStringLiteral("action"), immediateJson);
            },
            Qt::QueuedConnection);
        return true;
    }
    return startTask(spec);
}

bool StoreBackend::startAddFlathub()
{
    if (m_busy)
        return false;
    TaskSpec spec;
    QString immediateJson;
    if (!prepareAddFlathub(spec, immediateJson)) {
        QMetaObject::invokeMethod(
            this,
            [this, immediateJson]() {
                emit taskFinished(QStringLiteral("addFlathub"),
                                  immediateJson);
            },
            Qt::QueuedConnection);
        return true;
    }
    return startTask(spec);
}

bool StoreBackend::startTask(const TaskSpec &spec)
{
    if (m_busy)
        return false;
    m_spec = spec;
    m_out.clear();
    m_err.clear();
    m_timedOut = false;
    m_lastPercent = -1;
    m_lastProgressDetail.clear();

    m_proc = new QProcess(this);
    m_proc->setProgram(spec.program);
    m_proc->setArguments(spec.args);
    // No terminal is attached: prompts must fail/EOF, never hang
    // waiting for input nobody can type.
    m_proc->setStandardInputFile(QProcess::nullDevice());
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(QStringLiteral("DEBIAN_FRONTEND"),
               QStringLiteral("noninteractive"));
    m_proc->setProcessEnvironment(env);

    connect(m_proc, &QProcess::readyReadStandardOutput, this,
            [this]() { drainAsyncOutput(); });
    connect(m_proc, &QProcess::readyReadStandardError, this,
            [this]() { drainAsyncOutput(); });
    connect(m_proc,
            QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
            this,
            [this](int exitCode, QProcess::ExitStatus status) {
                drainAsyncOutput();
                ProcResult result;
                result.started = true;
                result.timedOut = m_timedOut;
                result.crashed = status == QProcess::CrashExit;
                result.exitCode = exitCode;
                result.stdOut = QString::fromUtf8(m_out);
                result.stdErr = QString::fromUtf8(m_err);
                completeAsyncTask(result);
            });
    connect(m_proc, &QProcess::errorOccurred, this,
            [this](QProcess::ProcessError error) {
                if (error != QProcess::FailedToStart)
                    return; // finished() reports the rest
                ProcResult result;
                result.started = false;
                result.exitCode = -1;
                result.stdErr = m_proc ? m_proc->errorString() : QString();
                completeAsyncTask(result);
            });

    m_timer = new QTimer(this);
    m_timer->setSingleShot(true);
    connect(m_timer, &QTimer::timeout, this, [this]() {
        m_timedOut = true;
        if (m_proc)
            m_proc->kill();
    });

    setBusy(true);
    emit taskProgress(spec.kind, -1, QStringLiteral("Starting…"));
    m_proc->start();
    m_timer->start(spec.timeoutMs);
    return true;
}

void StoreBackend::drainAsyncOutput()
{
    if (!m_proc)
        return;
    const QByteArray newOut = m_proc->readAllStandardOutput();
    const QByteArray newErr = m_proc->readAllStandardError();
    // Keep only the tail: a long download's progress output must
    // not grow without bound in memory (live sessions especially).
    const int kCap = 256 * 1024;
    m_out += newOut;
    if (m_out.size() > kCap)
        m_out = m_out.right(kCap);
    m_err += newErr;
    if (m_err.size() > kCap)
        m_err = m_err.right(kCap);

    // Progress: flatpak/apt/snap all print percentages as they
    // download/install ("Downloading… 45%", "Progress: [ 45%]").
    // Report the latest one; until any appears the UI shows an
    // indeterminate bar, so the user always sees that work is
    // happening and for which app (the QML side labels it).
    const QString chunk = QString::fromUtf8(newOut + newErr);
    if (chunk.isEmpty())
        return;
    static const QRegularExpression percentRe(
        QStringLiteral("(\\d{1,3})\\s*%"));
    int percent = m_lastPercent;
    auto it = percentRe.globalMatch(chunk);
    while (it.hasNext()) {
        const int value = it.next().captured(1).toInt();
        if (value >= 0 && value <= 100)
            percent = value;
    }
    QString detail = m_lastProgressDetail;
    const QStringList lines = chunk.split(
        QRegularExpression(QStringLiteral("[\\r\\n]+")),
        Qt::SkipEmptyParts);
    if (!lines.isEmpty())
        detail = lines.last().trimmed().left(120);
    if (percent != m_lastPercent || detail != m_lastProgressDetail) {
        m_lastPercent = percent;
        m_lastProgressDetail = detail;
        emit taskProgress(m_spec.kind, percent, detail);
    }
}

void StoreBackend::completeAsyncTask(const ProcResult &result)
{
    if (!m_busy)
        return; // already completed (e.g. error after finish)
    const TaskSpec spec = m_spec;
    if (m_timer) {
        m_timer->stop();
        m_timer->deleteLater();
        m_timer = nullptr;
    }
    if (m_proc) {
        m_proc->deleteLater();
        m_proc = nullptr;
    }
    const QString json = finishTask(spec, result);
    setBusy(false);
    emit taskFinished(spec.kind, json);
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
