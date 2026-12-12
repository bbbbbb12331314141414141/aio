// main.cpp — Tiny Qt6 QML launcher for the AFO Welcome Center.
//
// Qt 6 ships no `qmlscene`/`qml` runtime binary, so AFO apps that are pure
// QML get this minimal launcher: it creates the QML engine, exposes the
// AfoBridge helper object (real process/file/settings access — QML has no
// QProcess of its own), and loads Main.qml.
//
// Build (Debian 13, Qt 6.4): see launcher/CMakeLists.txt; the image build
// installs the result as /usr/lib/afo/afo-welcome.
//
// Extra flags:
//   --autostart            exit quietly when "Don't show again" is set
//   --screenshot <path>    render the window, save a PNG grab, then quit
//                          (verification hook; not used in normal runs)

#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QSettings>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>

#include <QObject>

class AfoBridge : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool dontShowAgain READ dontShowAgain WRITE setDontShowAgain NOTIFY dontShowAgainChanged)
    Q_PROPERTY(QString lastError READ lastError NOTIFY lastErrorChanged)
    Q_PROPERTY(QString appDir READ appDir CONSTANT)
    Q_PROPERTY(QString helpPath READ helpPath CONSTANT)

public:
    explicit AfoBridge(const QString &appDir, QObject *parent = nullptr)
        : QObject(parent)
        , m_appDir(appDir)
        , m_settings(configFilePath(), QSettings::IniFormat)
    {
    }

    static QString configFilePath()
    {
        return QStandardPaths::writableLocation(QStandardPaths::ConfigLocation)
            + QStringLiteral("/afo-welcome/settings.ini");
    }

    bool dontShowAgain() const
    {
        return m_settings.value(QStringLiteral("dontShowAgain"), false).toBool();
    }

    void setDontShowAgain(bool value)
    {
        if (dontShowAgain() == value)
            return;
        m_settings.setValue(QStringLiteral("dontShowAgain"), value);
        m_settings.sync();
        emit dontShowAgainChanged();
    }

    QString lastError() const { return m_lastError; }
    QString appDir() const { return m_appDir; }

    // First readable help document, repo layout first, installed layout second.
    QString helpPath() const
    {
        const QStringList candidates = {
            m_appDir + QStringLiteral("/../README.md"), // desktop/README.md (repo)
            m_appDir + QStringLiteral("/../../README.md"), // repo root README.md
            QStringLiteral("/usr/share/doc/all-for-one/README.md"),
            QStringLiteral("/usr/share/afo/README.md"),
        };
        for (const QString &path : candidates) {
            if (QFile::exists(QDir::cleanPath(path)))
                return QDir::cleanPath(path);
        }
        return {};
    }

    Q_INVOKABLE bool programExists(const QString &name) const
    {
        return !QStandardPaths::findExecutable(name).isEmpty();
    }

    Q_INVOKABLE bool startDetached(const QString &program, const QStringList &args)
    {
        const bool ok = QProcess::startDetached(program, args);
        if (!ok)
            setError(QStringLiteral("Could not start %1").arg(program));
        return ok;
    }

    // Run a program synchronously and return its stdout (empty on failure).
    Q_INVOKABLE QString runSync(const QString &program, const QStringList &args)
    {
        QProcess process;
        process.start(program, args);
        if (!process.waitForStarted(5000)) {
            setError(QStringLiteral("Could not start %1").arg(program));
            return {};
        }
        if (!process.waitForFinished(10000)) {
            process.kill();
            setError(QStringLiteral("%1 timed out").arg(program));
            return {};
        }
        if (process.exitCode() != 0) {
            setError(QString::fromUtf8(process.readAllStandardError()).trimmed());
            return {};
        }
        m_lastError.clear();
        emit lastErrorChanged();
        return QString::fromUtf8(process.readAllStandardOutput());
    }

    // Run system/afo-info/afo-info.py --json and return the JSON text.
    Q_INVOKABLE QString afoInfoJson()
    {
        const QStringList candidates = {
            m_appDir + QStringLiteral("/../../system/afo-info/afo-info.py"), // repo layout
            QStringLiteral("/usr/lib/afo/afo-info/afo-info.py"),
            QStringLiteral("/usr/share/afo/afo-info.py"),
        };
        for (const QString &path : candidates) {
            const QString clean = QDir::cleanPath(path);
            if (QFile::exists(clean))
                return runSync(QStringLiteral("python3"),
                               {clean, QStringLiteral("--json")});
        }
        setError(QStringLiteral("afo-info.py was not found"));
        return {};
    }

    // Resolve a brand asset (emblem, wordmark, icon) to a file:// URL.
    // Repo layout: <appDir>/../afo-brand/assets/<name>
    // Installed layout: /usr/lib/afo/qml/AFO/Brand/assets/<name>
    Q_INVOKABLE QString brandAsset(const QString &name) const
    {
        const QStringList candidates = {
            m_appDir + QStringLiteral("/../afo-brand/assets/") + name,
            QStringLiteral("/usr/lib/afo/qml/AFO/Brand/assets/") + name,
            m_appDir + QStringLiteral("/afo-brand/assets/") + name,
        };
        for (const QString &path : candidates) {
            const QString clean = QDir::cleanPath(path);
            if (QFile::exists(clean))
                return QUrl::fromLocalFile(clean).toString();
        }
        return {};
    }

    // Read a text file given as a plain path or a file:// URL.
    Q_INVOKABLE QString readTextFile(const QString &pathOrUrl)    {
        QString path = pathOrUrl;
        if (path.startsWith(QStringLiteral("file://")))
            path = QUrl(path).toLocalFile();
        QFile file(path);
        if (!file.open(QIODevice::ReadOnly | QIODevice::Text)) {
            setError(QStringLiteral("Could not read %1").arg(path));
            return {};
        }
        return QString::fromUtf8(file.readAll());
    }

signals:
    void dontShowAgainChanged();
    void lastErrorChanged();

private:
    void setError(const QString &message)
    {
        m_lastError = message;
        emit lastErrorChanged();
    }

    QString m_appDir;
    QSettings m_settings;
    QString m_lastError;
};

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("afo-welcome"));
    app.setOrganizationName(QStringLiteral("All For One"));

    QString qmlFile;
    QString screenshotPath;
    bool autostart = false;
    for (int i = 1; i < argc; ++i) {
        const QString arg = QString::fromLocal8Bit(argv[i]);
        if (arg == QStringLiteral("--autostart")) {
            autostart = true;
        } else if (arg == QStringLiteral("--screenshot") && i + 1 < argc) {
            screenshotPath = QString::fromLocal8Bit(argv[++i]);
        } else if (!arg.startsWith(QStringLiteral("-"))) {
            qmlFile = arg;
        }
    }

    // Default QML location: installed layout first, then next to the binary.
    if (qmlFile.isEmpty()) {
        const QString installed = QStringLiteral("/usr/share/afo/afo-welcome/Main.qml");
        qmlFile = QFile::exists(installed)
            ? installed
            : QCoreApplication::applicationDirPath() + QStringLiteral("/Main.qml");
    }
    const QString appDir = QDir::cleanPath(QFileInfo(qmlFile).absolutePath());

    AfoBridge bridge(appDir);
    if (autostart && bridge.dontShowAgain())
        return 0;

    QQmlApplicationEngine engine;
    // Installed brand module location (packaging installs AFO/Brand here).
    engine.addImportPath(QStringLiteral("/usr/lib/afo/qml"));
    engine.rootContext()->setContextProperty(QStringLiteral("AfoBridge"), &bridge);
    engine.load(QUrl::fromLocalFile(qmlFile));
    if (engine.rootObjects().isEmpty())
        return 1;

    if (!screenshotPath.isEmpty()) {
        QObject *root = engine.rootObjects().first();
        if (auto *window = qobject_cast<QQuickWindow *>(root)) {
            QTimer::singleShot(1500, &app, [window, screenshotPath, &app]() {
                const QImage grab = window->grabWindow();
                if (grab.save(screenshotPath))
                    qInfo("Screenshot saved to %s", qPrintable(screenshotPath));
                else
                    qWarning("Could not save screenshot to %s", qPrintable(screenshotPath));
                app.quit();
            });
        } else {
            qWarning("Root object is not a window; cannot take a screenshot");
            return 1;
        }
    }

    return app.exec();
}

#include "main.moc"
