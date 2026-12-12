// main.cpp — AFO Shield launcher host.
//
// Qt 6 ships no qmlscene, so AFO QML apps run in this tiny host: a
// QGuiApplication + QQmlApplicationEngine that loads Main.qml and exposes
// the SecurityBackend as the `securityBackend` context property. The same
// host pattern is used by the AFO Store (see desktop/afo-store/src/main.cpp);
// it is built from Debian packages only (qt6-base-dev,
// qt6-declarative-dev, g++, pkg-config).
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QUrl>
#include <QDebug>

#include "SecurityBackend.h"

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("AFO Shield"));
    app.setOrganizationName(QStringLiteral("All For One"));

    if (argc < 2) {
        qWarning() << "Usage: afo-security <path to Main.qml>";
        return 1;
    }

    SecurityBackend backend;
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("securityBackend"),
                                             &backend);
    // Extra import paths (the AFO/Brand module) come from QML_IMPORT_PATH,
    // which the launcher script sets up.
    engine.load(QUrl::fromLocalFile(QString::fromLocal8Bit(argv[1])));
    if (engine.rootObjects().isEmpty()) {
        qWarning() << "Failed to load" << argv[1];
        return 1;
    }
    return app.exec();
}
