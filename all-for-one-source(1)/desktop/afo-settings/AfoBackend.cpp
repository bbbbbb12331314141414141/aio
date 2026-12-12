#include "AfoBackend.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QProcess>
#include <QStandardPaths>
#include <QTextStream>
#include <QUrl>

namespace {

// Config file header — also documents the format for anyone reading it.
const char *kConfigHeader =
    "# AFO Settings configuration\n"
    "# Location: ~/.config/afo/settings.conf\n"
    "# Format: one key=value per line. Lines starting with # are comments.\n"
    "# Keys: accent (heroRed|green|gold|blue), darkMode (true|false),\n"
    "#       wallpaper (file name from the AFO brand wallpaper set).\n";

QStringList candidatePaths(const QStringList &relativeCandidates) {
    QStringList out;
    const QString appDir = QCoreApplication::applicationDirPath();
    for (const QString &rel : relativeCandidates) {
        out << QDir::cleanPath(appDir + QLatin1Char('/') + rel);
        out << QDir::cleanPath(QDir::currentPath() + QLatin1Char('/') + rel);
    }
    return out;
}

} // namespace

QString AfoBackend::findBrandDir() {
    const QString envDir = qEnvironmentVariable("AFO_BRAND_DIR");
    if (!envDir.isEmpty() && QFile::exists(envDir + "/tokens.json"))
        return QDir::cleanPath(envDir);
    // Installed layout (AFO image): brand module ships at
    // /usr/share/afo/afo-brand/ and is also reachable as AFO/Brand via
    // /usr/lib/afo/qml/AFO/Brand.
    for (const QString &p : {QStringLiteral("/usr/share/afo/afo-brand"),
                             QStringLiteral("/usr/lib/afo/qml/AFO/Brand")}) {
        if (QFile::exists(p + "/tokens.json"))
            return p;
    }
    for (const QString &p : candidatePaths({"../../afo-brand", "../afo-brand",
                                            "desktop/afo-brand"})) {
        if (QFile::exists(p + "/tokens.json"))
            return p;
    }
    return QString();
}

QString AfoBackend::findAfoInfo() {
    const QString envPath = qEnvironmentVariable("AFO_INFO_PY");
    if (!envPath.isEmpty() && QFile::exists(envPath))
        return QDir::cleanPath(envPath);
    // Installed layout (AFO image).
    if (QFile::exists(QStringLiteral("/usr/lib/afo/afo-info/afo-info.py")))
        return QStringLiteral("/usr/lib/afo/afo-info/afo-info.py");
    for (const QString &p : candidatePaths({"../../../system/afo-info/afo-info.py",
                                            "../../system/afo-info/afo-info.py",
                                            "../system/afo-info/afo-info.py",
                                            "system/afo-info/afo-info.py"})) {
        if (QFile::exists(p))
            return p;
    }
    return QString();
}

AfoBackend::AfoBackend(QObject *parent)
    : QObject(parent)
    , m_configPath(QStandardPaths::writableLocation(QStandardPaths::ConfigLocation)
                   + "/afo/settings.conf")
{
    const QString brandDir = findBrandDir();
    if (!brandDir.isEmpty())
        m_wallpaperDir = brandDir + "/wallpapers";
    m_afoInfoPath = findAfoInfo();
}

bool AfoBackend::autotest() const {
    return qEnvironmentVariableIsSet("AFO_SETTINGS_AUTOTEST");
}

bool AfoBackend::plasmaSettingsAvailable() const {
    return !QStandardPaths::findExecutable("kcmshell6").isEmpty()
        || !QStandardPaths::findExecutable("systemsettings").isEmpty();
}

QMap<QString, QString> AfoBackend::readConfig(QStringList *orderOut) const {
    QMap<QString, QString> values;
    QFile file(m_configPath);
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text))
        return values;
    QTextStream in(&file);
    while (!in.atEnd()) {
        const QString line = in.readLine().trimmed();
        if (line.isEmpty() || line.startsWith('#'))
            continue;
        const int eq = line.indexOf('=');
        if (eq <= 0)
            continue;
        const QString key = line.left(eq).trimmed();
        const QString value = line.mid(eq + 1).trimmed();
        if (!values.contains(key) && orderOut)
            orderOut->append(key);
        values.insert(key, value);
    }
    return values;
}

void AfoBackend::writeConfig(const QMap<QString, QString> &values,
                             const QStringList &order) const {
    QDir().mkpath(QFileInfo(m_configPath).absolutePath());
    QFile file(m_configPath);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Text | QIODevice::Truncate))
        return;
    QTextStream out(&file);
    out << kConfigHeader;
    QStringList keys = order;
    for (const QString &key : values.keys()) {
        if (!keys.contains(key))
            keys.append(key);
    }
    for (const QString &key : keys) {
        if (values.contains(key))
            out << key << '=' << values.value(key) << '\n';
    }
}

QString AfoBackend::configValue(const QString &key, const QString &defaultValue) const {
    return readConfig().value(key, defaultValue);
}

void AfoBackend::setConfigValue(const QString &key, const QString &value) {
    QStringList order;
    QMap<QString, QString> values = readConfig(&order);
    if (!values.contains(key))
        order.append(key);
    values.insert(key, value);
    writeConfig(values, order);
}

QVariantList AfoBackend::listWallpapers() const {
    QVariantList result;
    if (m_wallpaperDir.isEmpty())
        return result;
    const QDir dir(m_wallpaperDir);
    for (const QString &name : dir.entryList({"*.png"}, QDir::Files, QDir::Name)) {
        QVariantMap entry;
        entry.insert("name", name);
        entry.insert("url", QUrl::fromLocalFile(dir.absoluteFilePath(name)).toString());
        result.append(entry);
    }
    return result;
}

QString AfoBackend::runAfoInfo() const {
    if (m_afoInfoPath.isEmpty())
        return QString();
    QProcess proc;
    proc.start("python3", {m_afoInfoPath, "--json"});
    if (!proc.waitForFinished(5000))
        return QString();
    if (proc.exitCode() != 0)
        return QString();
    return QString::fromUtf8(proc.readAllStandardOutput()).trimmed();
}

bool AfoBackend::openSystemSettings(const QString &module) {
    // Plasma module ids to try, in order. kcmshell6 exits quickly with an
    // error for an unknown module, but startDetached still reports success,
    // so the first candidate is the best-known id for that area.
    QStringList candidates;
    if (module == "network")
        candidates = {"kcm_networkmanagement", "network"};
    else if (module == "sound")
        candidates = {"kcm_pulseaudio", "audio"};
    else
        candidates = {module};

    if (!QStandardPaths::findExecutable("kcmshell6").isEmpty()) {
        for (const QString &candidate : candidates) {
            if (QProcess::startDetached("kcmshell6", {candidate}))
                return true;
        }
        return false;
    }
    if (!QStandardPaths::findExecutable("systemsettings").isEmpty())
        return QProcess::startDetached("systemsettings", {});
    return false;
}

bool AfoBackend::applyWallpaper(const QString &fileUrl) {
    if (QStandardPaths::findExecutable("plasma-apply-wallpaperimage").isEmpty())
        return false;
    const QString localPath = QUrl(fileUrl).toLocalFile();
    if (localPath.isEmpty())
        return false;
    return QProcess::startDetached("plasma-apply-wallpaperimage", {localPath});
}
