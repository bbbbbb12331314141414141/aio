// main.cpp — AFO Files launcher binary (Qt6 QML runtime).
// Loads Main.qml next to this binary (or /usr/share/afo/afo-files/Main.qml
// once installed) and exposes the AFO.Brand import path plus the
// FileModel C++ backend to QML. Uses only Debian Qt6 packages.
#include <QDir>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QUrl>

#include "FileModel.h"

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("AFO Files"));
    app.setOrganizationName(QStringLiteral("All For One"));
    app.setApplicationVersion(QStringLiteral("0.1.0"));

    qmlRegisterType<FileModel>("AFO.Files", 1, 0, "FileModel");

    QQmlApplicationEngine engine;

    const QString appDir = QCoreApplication::applicationDirPath();
    // Brand module: <appdir>/imports/AFO/Brand -> ../../afo-brand (symlink)
    // in the repo tree; installed layout (AFO image) exposes the brand
    // module as AFO/Brand under /usr/lib/afo/qml.
    engine.addImportPath(appDir + QStringLiteral("/imports"));
    engine.addImportPath(QStringLiteral("/usr/lib/afo/qml"));

    // Brand asset directory, for sidebar/toolbar icons in Main.qml.
    // Installed layout first: /usr/lib/afo/qml/AFO/Brand/assets.
    QString brandAssets = QStringLiteral("/usr/lib/afo/qml/AFO/Brand/assets");
    if (!QDir(brandAssets).exists())
        brandAssets = appDir + QStringLiteral("/imports/AFO/assets");
    if (!QDir(brandAssets).exists())
        brandAssets = appDir + QStringLiteral("/../afo-brand/assets");
    engine.rootContext()->setContextProperty(
        QStringLiteral("brandAssets"),
        QUrl::fromLocalFile(QDir::cleanPath(brandAssets)).toString());

    QString mainQml = appDir + QStringLiteral("/Main.qml");
    if (!QFile::exists(mainQml))
        mainQml = QStringLiteral("/usr/share/afo/afo-files/Main.qml");

    engine.load(QUrl::fromLocalFile(mainQml));
    if (engine.rootObjects().isEmpty())
        return 1;
    return app.exec();
}
