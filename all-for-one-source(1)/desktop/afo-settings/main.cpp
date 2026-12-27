// afo-settings — minimal Qt 6 QML launcher for AFO Settings.
//
// Qt 6 has no qmlscene; a real QML app is a small C++ host around
// QQmlApplicationEngine. This host:
//   * exposes AfoBackend to QML as the context property `afoBackend`
//     (config file, wallpaper list, afo-info via QProcess, Plasma
//     System Settings launching),
//   * stages the AFO.Brand QML module on an import path without touching
//     desktop/afo-brand/ (a symlink under the temp dir, created here),
//   * supports --screenshot <png> (render, grab the window, save, quit)
//     --panel <name> (open on a given panel) and --width/--height
//     (render at a given window size) for verification.
//
// Build with CMake (see CMakeLists.txt); afo-settings.sh does that.

#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QImage>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QStandardPaths>
#include <QString>
#include <QTimer>

#include "AfoBackend.h"

namespace {

QString findBrandDir() {
    const QString envDir = qEnvironmentVariable("AFO_BRAND_DIR");
    if (!envDir.isEmpty() && QFile::exists(envDir + "/tokens.json"))
        return QDir::cleanPath(envDir);
    const QString appDir = QCoreApplication::applicationDirPath();
    const QStringList candidates = {
        // Installed layout (AFO image): brand module ships at
        // /usr/share/afo/afo-brand/ and is also reachable as AFO/Brand
        // via /usr/lib/afo/qml/AFO/Brand.
        QStringLiteral("/usr/share/afo/afo-brand"),
        QStringLiteral("/usr/lib/afo/qml/AFO/Brand"),
        // Binary in desktop/afo-settings/.build/
        QDir::cleanPath(appDir + "/../../afo-brand"),
        // Binary directly in desktop/afo-settings/
        QDir::cleanPath(appDir + "/../afo-brand"),
        // Launched from inside desktop/afo-settings/
        QDir::cleanPath(QDir::currentPath() + "/../afo-brand"),
        // Launched from the repo root
        QDir::cleanPath(QDir::currentPath() + "/desktop/afo-brand"),
    };
    for (const QString &p : candidates) {
        if (QFile::exists(p + "/tokens.json"))
            return p;
    }
    return QString();
}

// Stage <tmp>/afo-qml-imports/AFO/Brand -> <brand dir> so that
// `import AFO.Brand 1.0` resolves. The brand tree itself is untouched.
bool stageBrandImports(const QString &brandDir, QString *importPath) {
    if (brandDir.isEmpty())
        return false;
    const QString staging = QStandardPaths::writableLocation(QStandardPaths::TempLocation)
        + "/afo-qml-imports";
    QDir().mkpath(staging + "/AFO");
    const QString link = staging + "/AFO/Brand";
    QFile::remove(link);
    if (!QFile::link(brandDir, link))
        return false;
    *importPath = staging;
    return true;
}

} // namespace

int main(int argc, char *argv[]) {
    QGuiApplication app(argc, argv);
    app.setApplicationName("afo-settings");
    app.setOrganizationName("afo");

    QString screenshotPath;
    QString initialPanel;
    int windowWidth = 0;
    int windowHeight = 0;
    for (int i = 1; i < argc; ++i) {
        const QString arg = QString::fromLocal8Bit(argv[i]);
        if (arg == "--screenshot" && i + 1 < argc)
            screenshotPath = QString::fromLocal8Bit(argv[++i]);
        else if (arg == "--panel" && i + 1 < argc)
            initialPanel = QString::fromLocal8Bit(argv[++i]);
        else if (arg == "--width" && i + 1 < argc)
            windowWidth = QString::fromLocal8Bit(argv[++i]).toInt();
        else if (arg == "--height" && i + 1 < argc)
            windowHeight = QString::fromLocal8Bit(argv[++i]).toInt();
    }

    AfoBackend backend;
    QQmlApplicationEngine engine;

    // Installed layout (AFO image): the brand module is exposed as
    // AFO/Brand under /usr/lib/afo/qml. The staged temp-dir import path
    // below is the repo-layout fallback.
    engine.addImportPath(QStringLiteral("/usr/lib/afo/qml"));
    QString importPath;
    if (stageBrandImports(findBrandDir(), &importPath))
        engine.addImportPath(importPath);

    engine.rootContext()->setContextProperty("afoBackend", &backend);
    if (!initialPanel.isEmpty())
        engine.rootContext()->setContextProperty("initialPanel", initialPanel);

    const QString appDir = QCoreApplication::applicationDirPath();
    QString mainQml = QStringLiteral("/usr/share/afo/afo-settings/Main.qml");
    if (!QFile::exists(mainQml))
        mainQml = QDir::cleanPath(appDir + "/../Main.qml");
    if (!QFile::exists(mainQml))
        mainQml = QDir::cleanPath(QDir::currentPath() + "/Main.qml");
    engine.load(QUrl::fromLocalFile(mainQml));

    if (engine.rootObjects().isEmpty())
        return 1;

    if (windowWidth > 0 || windowHeight > 0) {
        // Verification hook: render at a narrow size to check layout.
        if (QQuickWindow *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first())) {
            if (windowWidth > 0) window->setWidth(windowWidth);
            if (windowHeight > 0) window->setHeight(windowHeight);
        }
    }

    if (!screenshotPath.isEmpty()) {
        QQuickWindow *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        if (!window)
            return 1;
        // Give the scene a moment to render, then grab and quit.
        QTimer::singleShot(2000, &app, [window, screenshotPath]() {
            const QImage image = window->grabWindow();
            if (!image.save(screenshotPath, "PNG"))
                qWarning("afo-settings: failed to save screenshot to %s",
                         qPrintable(screenshotPath));
            QCoreApplication::quit();
        });
    }

    return app.exec();
}
