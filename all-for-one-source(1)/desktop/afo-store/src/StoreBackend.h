// StoreBackend.h — AFO Store install-state backend.
//
// Reads install state with dpkg-query (Debian), `flatpak info`
// (Flatpak) or `snap list` (Snap) and performs installs/removals
// through pkexec apt (Debian), flatpak (Flathub) or pkexec snap
// (Snap). It never claims success it did not observe: after every
// action it re-queries the real install state and reports the exact
// command, exit code and captured output.
//
// Flatpak support is first-class, not browse-only: the backend also
// knows whether the Flathub remote is configured (checkFlathub),
// can add it with the user's approval (addFlathub, via pkexec), and
// refuses a Flatpak install up front — with the exact fix — when the
// remote is missing, instead of letting `flatpak install` fail
// cryptically. Removals do not need the remote.
//
// Snap support is first-class the same way: the backend knows
// whether snapd is present and responding (checkSnapd) and refuses
// a Snap install/remove up front — with the exact fix — when snapd
// is missing or not running. snapd itself is a Debian package
// (see README.md): it must be in the image for Snap to work.
#pragma once

#include <QObject>
#include <QString>

class StoreBackend : public QObject
{
    Q_OBJECT
public:
    explicit StoreBackend(QObject *parent = nullptr);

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
    // confirms the requested end state.
    Q_INVOKABLE QString runAction(const QString &action,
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
    // afterwards by re-reading `flatpak remote-list`.
    Q_INVOKABLE QString addFlathub();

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
    static bool validDebName(const QString &name);
    static bool validFlatpakId(const QString &id);
    static bool validSnapName(const QString &name);
    static QString tailText(const QString &text, int maxChars);
    // Empty when flatpak is not on PATH.
    static QString flatpakExecutable();
    // Empty when snap is not on PATH.
    static QString snapExecutable();
    // True when `flatpak remote-list` names the flathub remote.
    // Assumes flatpak exists; false on any error or timeout.
    static bool flathubConfigured(const QString &flatpak);
    static QStringList remoteNames(const QString &flatpak);
};
