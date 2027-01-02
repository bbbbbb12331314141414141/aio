// StoreBackend.h — AFO Store install-state backend.
//
// Reads install state with dpkg-query (Debian), `flatpak info`
// (Flatpak) or `snap list` (Snap) and performs installs/removals
// through pkexec apt (Debian), flatpak (Flathub) or pkexec snap
// (Snap). It never claims success it did not observe: after every
// action it re-queries the real install state and reports the exact
// command, exit code and captured output.
//
// Install/remove/Add-Flathub run ASYNCHRONOUSLY through
// startAction()/startAddFlathub(): the command runs in a QProcess
// owned by the backend and the result JSON arrives via the
// taskFinished() signal, so the QML window keeps repainting (and
// the polkit prompt stays usable) during a minutes-long download.
// The synchronous runAction()/addFlathub() remain for tests and as
// a fallback for an older QML/binary pairing; they must not be
// called from the UI thread for a real install — blocking it froze
// the whole window for the entire download (Adrian's 2027-01-01
// live-session Spotify install looked like a crash and never
// completed).
//
// Flatpak installs are system-wide, matching the image: the
// permissions hook registers the `flathub` remote with
// `flatpak remote-add --system` (from the shipped
// /etc/flatpak/remotes.d/flathub.flatpakrepo, no network needed),
// so the backend checks `flatpak remote-list --system` and installs
// with `flatpak install --system -y --noninteractive flathub <id>`.
// The backend also knows whether the Flathub remote is configured
// (checkFlathub), can add it with the user's approval (addFlathub,
// via pkexec), and refuses a Flatpak install up front — with the
// exact fix — when the remote is missing, instead of letting
// `flatpak install` fail cryptically. Removals do not need the
// remote.
//
// Snap support is first-class the same way: the backend knows
// whether snapd is present and responding (checkSnapd) and refuses
// a Snap install/remove up front — with the exact fix — when snapd
// is missing or not running. snapd itself is a Debian package
// (see README.md): it must be in the image for Snap to work.
#pragma once

#include <QByteArray>
#include <QObject>
#include <QString>
#include <QStringList>

class QProcess;
class QTimer;

class StoreBackend : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
public:
    explicit StoreBackend(QObject *parent = nullptr);
    ~StoreBackend() override;

    bool busy() const { return m_busy; }

    // Returns a JSON string:
    // {"installed": bool, "version": string, "state": "installed" |
    //  "not-installed" | "unknown", "message": string}
    Q_INVOKABLE QString checkStatus(const QString &package,
                                    const QString &source,
                                    const QString &flatpakId);

    // action is "install" or "remove". Returns a JSON string:
    // {"command": string, "exitCode": int, "stdout": string,
    //  "stderr": string, "installed": bool, "ok": bool, "message": string}
    // "installed" is the state re-queried AFTER the action ran.
    // "ok" is true only when the command exited 0 AND the re-query
    // confirms the requested end state. "message" is empty on
    // success and a human-readable failure (with the command's own
    // last error line) otherwise.
    // SYNCHRONOUS: blocks the caller for the whole command. The UI
    // must use startAction() instead.
    Q_INVOKABLE QString runAction(const QString &action,
                                  const QString &package,
                                  const QString &source,
                                  const QString &flatpakId);

    // Asynchronous runAction(): returns false (starting nothing)
    // when another task is already running; otherwise returns true
    // and emits taskFinished("action", <same JSON as runAction>)
    // when the command — or an up-front refusal — completes. The
    // GUI thread is never blocked on the download itself.
    Q_INVOKABLE bool startAction(const QString &action,
                                 const QString &package,
                                 const QString &source,
                                 const QString &flatpakId);

    // Flathub remote state. Returns a JSON string:
    // {"flatpakInstalled": bool, "flathubConfigured": bool,
    //  "remotes": [string], "message": string}
    Q_INVOKABLE QString checkFlathub();

    // Adds the Flathub remote (system-wide, via pkexec so the user
    // approves it) when it is not already configured. Idempotent:
    // already-configured reports ok without running anything.
    // Returns a JSON string:
    // {"command": string, "exitCode": int, "stdout": string,
    //  "stderr": string, "ok": bool, "message": string}
    // "ok" is true only when the remote is confirmed configured
    // afterwards by re-reading `flatpak remote-list --system`.
    // SYNCHRONOUS: the UI must use startAddFlathub() instead.
    Q_INVOKABLE QString addFlathub();

    // Asynchronous addFlathub(); result via
    // taskFinished("addFlathub", <same JSON as addFlathub>).
    Q_INVOKABLE bool startAddFlathub();

    // snapd state. Returns a JSON string:
    // {"snapInstalled": bool, "snapdResponding": bool,
    //  "message": string}
    // "snapInstalled" means the `snap` command exists on PATH;
    // "snapdResponding" means `snap version` completed, which
    // requires the snapd service to be running.
    Q_INVOKABLE QString checkSnapd();

    static QString flathubRepoUrl()
    {
        return QStringLiteral(
            "https://dl.flathub.org/repo/flathub.flatpakrepo");
    }

signals:
    void busyChanged();
    // kind is "action" or "addFlathub"; resultJson has the same
    // shape as the synchronous counterpart's return value.
    void taskFinished(const QString &kind, const QString &resultJson);
    // Progress while an async task runs: percent is 0-100 when the
    // command's own output reports one (flatpak/apt/snap all print
    // percentages), or -1 when it has not (yet) — the UI then shows
    // an indeterminate bar. detail is the command's latest output
    // line, trimmed for display.
    void taskProgress(const QString &kind, int percent,
                      const QString &detail);

private:
    struct ProcResult {
        int exitCode = -1;
        QString stdOut;
        QString stdErr;
        bool started = false;
        bool timedOut = false;
        bool crashed = false;
    };

    // One prepared install/remove/add-flathub command: everything
    // needed to run it (sync or async) and to build the result
    // JSON afterwards, so both paths report identically.
    struct TaskSpec {
        QString kind; // "action" | "addFlathub"
        QString program;
        QStringList args;
        QString command; // human-readable, shown in the UI
        QString action;
        QString package;
        QString source;
        QString flatpakId;
        bool installing = false;
        int timeoutMs = 600000;
    };

    static ProcResult runProcess(const QString &program,
                                 const QStringList &args, int timeoutMs);
    static bool validDebName(const QString &name);
    static bool validFlatpakId(const QString &id);
    static bool validSnapName(const QString &name);
    static QString tailText(const QString &text, int maxChars);
    // Empty when flatpak is not on PATH.
    static QString flatpakExecutable();
    // Empty when snap is not on PATH.
    static QString snapExecutable();
    // True when `flatpak remote-list --system` names the flathub
    // remote (the scope installs use). Assumes flatpak exists;
    // false on any error or timeout.
    static bool flathubConfigured(const QString &flatpak);
    static QStringList remoteNames(const QString &flatpak);

    // Prepare a task. Returns true with `spec` ready to run, or
    // false with `immediateJson` holding the finished result (an
    // up-front refusal / already-configured report — nothing ran).
    bool prepareAction(const QString &action, const QString &package,
                       const QString &source, const QString &flatpakId,
                       TaskSpec &spec, QString &immediateJson);
    bool prepareAddFlathub(TaskSpec &spec, QString &immediateJson);
    // Build the result JSON for a task whose command has finished:
    // re-queries the real state and fills message on failure.
    QString finishTask(const TaskSpec &spec, const ProcResult &result);
    QString failureMessage(const TaskSpec &spec, const ProcResult &result,
                           bool installedAfter);
    bool currentInstalled(const QString &package, const QString &source,
                          const QString &flatpakId);

    bool startTask(const TaskSpec &spec);
    void setBusy(bool busy);
    void drainAsyncOutput();
    void completeAsyncTask(const ProcResult &result);

    bool m_busy = false;
    QProcess *m_proc = nullptr;
    QTimer *m_timer = nullptr;
    TaskSpec m_spec;
    QByteArray m_out;
    QByteArray m_err;
    bool m_timedOut = false;
    int m_lastPercent = -1;
    QString m_lastProgressDetail;
};
