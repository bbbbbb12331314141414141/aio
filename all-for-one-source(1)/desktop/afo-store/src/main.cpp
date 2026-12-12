// main.cpp — AFO Store launcher host.
//
// Qt 6 ships no qmlscene, so AFO QML apps run in this tiny host: a
// QGuiApplication + QQmlApplicationEngine that loads Main.qml and exposes
// the StoreBackend as the `storeBackend` context property. The same host
// pattern is used by the other AFO desktop apps; it is built from Debian
// packages only (qt6-base-dev, qt6-declarative-dev, g++, pkg-config).
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QUrl>
#include <QDebug>

#include "StoreBackend.h"

int main(int argc, char *argv[])
{
    // Local-file XMLHttpRequest (apps.json) is disabled by default in Qt 6;
    // the store loads its own catalogue file, so allow it before the engine
    // is created. The launcher script also exports this variable.
    qputenv("QML_XHR_ALLOW_FILE_READ", "1");

    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("AFO Store"));
    app.setOrganizationName(QStringLiteral("All For One"));

    // QML file: explicit argument first (repo layout via afo-store.sh),
    // then the installed layout (/usr/share/afo/afo-store/Main.qml).
    QString qmlFile;
    if (argc >= 2)
        qmlFile = QString::fromLocal8Bit(argv[1]);
    else if (QFile::exists(QStringLiteral("/usr/share/afo/afo-store/Main.qml")))
        qmlFile = QStringLiteral("/usr/share/afo/afo-store/Main.qml");
    if (qmlFile.isEmpty()) {
        qWarning() << "Usage: afo-store <path to Main.qml>";
        return 1;
    }

    StoreBackend backend;
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("storeBackend"),
                                             &backend);
    // Installed layout (AFO image): the brand module is exposed as
    // AFO/Brand under /usr/lib/afo/qml. Extra import paths for the repo
    // layout still come from QML_IMPORT_PATH, which the launcher script
    // sets up.
    engine.addImportPath(QStringLiteral("/usr/lib/afo/qml"));
    engine.load(QUrl::fromLocalFile(qmlFile));
    if (engine.rootObjects().isEmpty()) {
        qWarning() << "Failed to load" << qmlFile;
        return 1;
    }
    return app.exec();
}
