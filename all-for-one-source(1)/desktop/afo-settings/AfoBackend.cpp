#include "AfoBackend.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QProcess>
#include <QStandardPaths>
#include <QTextStream>
#include <QUrl>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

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
    for (const QString &name : dir.entryList({"*.png", "*.jpg", "*.jpeg"}, QDir::Files, QDir::Name)) {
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

bool AfoBackend::applyAppearance(bool dark) {
    const QString scheme = dark ? QStringLiteral("AFODark")
                                : QStringLiteral("AFOLight");
    const QString lnf = dark ? QStringLiteral("org.allforone.desktop")
                             : QStringLiteral("org.allforone.light");
    const QString icons = dark ? QStringLiteral("breeze-dark")
                               : QStringLiteral("breeze");
    bool any = false;
    bool ok = false;
    if (!QStandardPaths::findExecutable("plasma-apply-colorscheme").isEmpty()) {
        runTool("plasma-apply-colorscheme", {scheme}, &ok);
        any = any || ok;
    }
    if (!QStandardPaths::findExecutable("plasma-apply-desktoptheme").isEmpty()) {
        runTool("plasma-apply-desktoptheme", {scheme}, &ok);
        any = any || ok;
    }
    // Config keys the apply tools do not cover (and the fallback when
    // they are absent): color scheme, look-and-feel id, icons,
    // Plasma desktop theme and the KSplash splash theme.
    QString writer;
    for (const QString &candidate : {QStringLiteral("kwriteconfig6"),
                                     QStringLiteral("kwriteconfig5")}) {
        if (!QStandardPaths::findExecutable(candidate).isEmpty()) {
            writer = candidate;
            break;
        }
    }
    if (!writer.isEmpty()) {
        const QList<QStringList> writes = {
            {"--file", "kdeglobals", "--group", "General",
             "--key", "ColorScheme", scheme},
            {"--file", "kdeglobals", "--group", "KDE",
             "--key", "LookAndFeelPackage", lnf},
            {"--file", "kdeglobals", "--group", "Icons",
             "--key", "Theme", icons},
            {"--file", "plasmarc", "--group", "Theme",
             "--key", "name", scheme},
            {"--file", "ksplashrc", "--group", "KSplash",
             "--key", "Theme", lnf},
        };
        for (const QStringList &args : writes) {
            runTool(writer, args, &ok);
            any = any || ok;
        }
    }
    if (!any)
        setError(QStringLiteral(
            "Plasma theme tools not found (plasma-apply-colorscheme / "
            "kwriteconfig6); saved the choice only."));
    return any;
}

QString AfoBackend::runTool(const QString &program, const QStringList &args,
                            bool *ok) {
    if (ok) *ok = false;
    if (QStandardPaths::findExecutable(program).isEmpty()) {
        setError(program + QStringLiteral(" is not installed"));
        return {};
    }
    QProcess p;
    p.start(program, args);
    if (!p.waitForStarted(5000)) { setError(program + " did not start"); return {}; }
    if (!p.waitForFinished(30000)) {
        p.kill(); setError(program + " timed out"); return {};
    }
    const QString out = QString::fromUtf8(p.readAllStandardOutput());
    if (p.exitCode() != 0) {
        QString err = QString::fromUtf8(p.readAllStandardError()).trimmed();
        setError(err.isEmpty() ? program + " failed" : err);
        return out;
    }
    if (ok) *ok = true;
    setError(QString());
    return out;
}

namespace {
// nmcli -t escapes ':' and '\\' in field values.
QStringList nmFields(const QString &line) {
    QStringList fields; QString cur;
    for (int i = 0; i < line.size(); ++i) {
        if (line[i] == '\\' && i + 1 < line.size()) cur += line[++i];
        else if (line[i] == ':') { fields << cur; cur.clear(); }
        else cur += line[i];
    }
    fields << cur;
    return fields;
}
} // namespace

QString AfoBackend::networkStatus() {
    QJsonObject root;
    bool ok = false;
    const QString general = runTool("nmcli",
        {"-t", "-f", "STATE,CONNECTIVITY,WIFI-HW,WIFI,WWAN-HW,WWAN",
         "general"}, &ok);
    root["available"] = ok;
    if (!ok) {
        root["error"] = m_lastError;
        return QString::fromUtf8(QJsonDocument(root).toJson(QJsonDocument::Compact));
    }
    const QStringList g = nmFields(general.trimmed());
    root["state"] = g.value(0);
    root["connectivity"] = g.value(1);
    root["wifiHw"] = g.value(2);
    root["wifi"] = g.value(3);
    root["networking"] = runTool("nmcli", {"networking"}).trimmed();

    QJsonArray devices;
    const QString devOut = runTool("nmcli",
        {"-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device", "status"});
    for (const QString &line : devOut.split('\n', Qt::SkipEmptyParts)) {
        const QStringList f = nmFields(line);
        QJsonObject d{{"device", f.value(0)}, {"type", f.value(1)},
                      {"state", f.value(2)}, {"connection", f.value(3)}};
        if (f.value(2) == "connected") {
            const QString show = runTool("nmcli",
                {"-t", "-f", "IP4.ADDRESS,IP4.GATEWAY,IP4.DNS",
                 "device", "show", f.value(0)});
            QStringList ips, dns; QString gw;
            for (const QString &l : show.split('\n', Qt::SkipEmptyParts)) {
                const QStringList kv = nmFields(l);
                if (kv.value(0).startsWith("IP4.ADDRESS")) ips << kv.value(1);
                else if (kv.value(0).startsWith("IP4.GATEWAY")) gw = kv.value(1);
                else if (kv.value(0).startsWith("IP4.DNS")) dns << kv.value(1);
            }
            d["ip4"] = ips.join(", ");
            d["gateway"] = gw;
            d["dns"] = dns.join(", ");
        }
        devices.append(d);
    }
    root["devices"] = devices;

    QJsonArray conns;
    const QString connOut = runTool("nmcli",
        {"-t", "-f", "NAME,TYPE,DEVICE,ACTIVE", "connection", "show"});
    for (const QString &line : connOut.split('\n', Qt::SkipEmptyParts)) {
        const QStringList f = nmFields(line);
        conns.append(QJsonObject{{"name", f.value(0)}, {"type", f.value(1)},
                                 {"device", f.value(2)},
                                 {"active", f.value(3) == "yes"}});
    }
    root["connections"] = conns;

    QJsonArray wifi;
    if (root["wifi"].toString() == "enabled") {
        const QString wifiOut = runTool("nmcli",
            {"-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY",
             "device", "wifi", "list"});
        QSet<QString> seen;
        for (const QString &line : wifiOut.split('\n', Qt::SkipEmptyParts)) {
            const QStringList f = nmFields(line);
            if (f.value(1).isEmpty() || seen.contains(f.value(1))) continue;
            seen.insert(f.value(1));
            wifi.append(QJsonObject{{"inUse", f.value(0) == "*"},
                                    {"ssid", f.value(1)},
                                    {"signal", f.value(2).toInt()},
                                    {"security", f.value(3)}});
        }
    }
    root["wifiNetworks"] = wifi;
    return QString::fromUtf8(QJsonDocument(root).toJson(QJsonDocument::Compact));
}

bool AfoBackend::networkAction(const QString &action, const QString &arg,
                               const QString &password) {
    QStringList args;
    if (action == "networking-on") args = {"networking", "on"};
    else if (action == "networking-off") args = {"networking", "off"};
    else if (action == "wifi-on") args = {"radio", "wifi", "on"};
    else if (action == "wifi-off") args = {"radio", "wifi", "off"};
    else if (action == "rescan") args = {"device", "wifi", "rescan"};
    else if (action == "connect") args = {"connection", "up", arg};
    else if (action == "disconnect") args = {"connection", "down", arg};
    else if (action == "forget") args = {"connection", "delete", arg};
    else if (action == "wifi-connect") {
        args = {"device", "wifi", "connect", arg};
        if (!password.isEmpty()) args << "password" << password;
    } else { setError("Unknown network action: " + action); return false; }
    bool ok = false;
    runTool("nmcli", args, &ok);
    return ok;
}

QString AfoBackend::soundStatus() {
    QJsonObject root;
    bool ok = false;
    const QString vol = runTool("pactl",
        {"get-sink-volume", "@DEFAULT_SINK@"}, &ok);
    root["available"] = ok;
    if (!ok) {
        root["error"] = m_lastError;
        return QString::fromUtf8(QJsonDocument(root).toJson(QJsonDocument::Compact));
    }
    // "Volume: front-left: 32768 /  50% / -18.06 dB, ..."
    int percent = -1;
    const int pct = vol.indexOf('%');
    if (pct > 0) {
        int start = pct - 1;
        while (start >= 0 && vol[start].isDigit()) --start;
        percent = vol.mid(start + 1, pct - start - 1).toInt();
    }
    root["volume"] = percent;
    root["muted"] = runTool("pactl",
        {"get-sink-mute", "@DEFAULT_SINK@"}).contains("yes");
    root["sink"] = runTool("pactl", {"get-default-sink"}).trimmed();
    QJsonArray sinks;
    const QString list = runTool("pactl", {"list", "short", "sinks"});
    for (const QString &line : list.split('\n', Qt::SkipEmptyParts)) {
        const QStringList f = line.split('\t');
        sinks.append(QJsonObject{{"name", f.value(1)},
                                 {"state", f.value(4)}});
    }
    root["sinks"] = sinks;
    return QString::fromUtf8(QJsonDocument(root).toJson(QJsonDocument::Compact));
}

bool AfoBackend::soundAction(const QString &action, int value) {
    QStringList args;
    if (action == "volume")
        args = {"set-sink-volume", "@DEFAULT_SINK@",
                QString::number(qBound(0, value, 150)) + "%"};
    else if (action == "mute")
        args = {"set-sink-mute", "@DEFAULT_SINK@", value ? "1" : "0"};
    else { setError("Unknown sound action: " + action); return false; }
    bool ok = false;
    runTool("pactl", args, &ok);
    return ok;
}


// --- Detailed categories -------------------------------------------------
namespace {
QJsonObject actionObj(const QString &id, const QString &label) {
    return QJsonObject{{"id", id}, {"label", label}};
}
}

QString AfoBackend::systemStatus(const QString &panel) {
    QJsonObject root;
    QJsonArray lines, actions;
    auto addLines = [&](const QString &out, int maxLines = 14) {
        for (const QString &l : out.split('\n', Qt::SkipEmptyParts)) {
            if (lines.size() >= maxLines) break;
            lines.append(l.trimmed());
        }
    };
    if (panel == "display") {
        root["title"] = "Display";
        bool ok = false;
        addLines(runTool("kscreen-doctor", {"-o"}, &ok));
        if (!ok) lines.append("kscreen-doctor unavailable on this host.");
        actions.append(actionObj("open:kcm_kscreen", "Resolution && layout (Plasma)"));
    } else if (panel == "bluetooth") {
        root["title"] = "Bluetooth";
        addLines(runTool("bluetoothctl", {"show"}), 8);
        lines.append("Paired/known devices:");
        addLines(runTool("bluetoothctl", {"devices"}), 10);
        actions.append(actionObj("bt-on", "Power on"));
        actions.append(actionObj("bt-off", "Power off"));
        actions.append(actionObj("bt-scan", "Scan (10s)"));
        actions.append(actionObj("open:kcm_bluetooth", "Pair devices (Plasma)"));
    } else if (panel == "power") {
        root["title"] = "Power";
        lines.append("Active profile: " +
                     runTool("powerprofilesctl", {"get"}).trimmed());
        addLines(runTool("powerprofilesctl", {"list"}), 6);
        const QString bat = runTool("upower", {"-i",
            "/org/freedesktop/UPower/devices/battery_BAT0"});
        for (const QString &l : bat.split('\n'))
            if (l.contains("state:") || l.contains("percentage:") ||
                l.contains("time to"))
                lines.append(l.trimmed());
        if (lines.size() <= 2)
            lines.append("No battery reported (desktop/VM).");
        actions.append(actionObj("profile:performance", "Performance"));
        actions.append(actionObj("profile:balanced", "Balanced"));
        actions.append(actionObj("profile:power-saver", "Power saver"));
        actions.append(actionObj("open:kcm_powerdevilprofilesconfig",
                                 "Sleep && screen (Plasma)"));
    } else if (panel == "users") {
        root["title"] = "Users";
        lines.append("Signed in: " + runTool("id", {"-un"}).trimmed() +
                     " (" + runTool("id", {}).trimmed() + ")");
        const QString passwd = runTool("getent", {"passwd"});
        for (const QString &l : passwd.split('\n', Qt::SkipEmptyParts)) {
            const QStringList f = l.split(':');
            if (f.size() > 6 && f[2].toInt() >= 1000 && f[2].toInt() < 60000)
                lines.append(f[0] + "  uid " + f[2] + "  " + f[5] +
                             "  " + f[6]);
        }
        actions.append(actionObj("open:kcm_users",
                                 "Add/remove users (Plasma, admin)"));
    } else if (panel == "datetime") {
        root["title"] = "Date, Time && Language";
        addLines(runTool("timedatectl", {}), 10);
        lines.append("Locale/keyboard:");
        addLines(runTool("localectl", {}), 6);
        actions.append(actionObj("ntp-on", "Automatic time (NTP) on"));
        actions.append(actionObj("ntp-off", "Automatic time (NTP) off"));
        actions.append(actionObj("open:kcm_clock", "Date && time (Plasma)"));
        actions.append(actionObj("open:kcm_regionandlang",
                                 "Language && region (Plasma)"));
    } else if (panel == "accessibility") {
        root["title"] = "Accessibility";
        const QString anim = runTool("kreadconfig6",
            {"--file", "kdeglobals", "--group", "KDE",
             "--key", "AnimationDurationFactor"}).trimmed();
        lines.append("Animation duration factor: " +
                     (anim.isEmpty() ? QString("1 (default)") : anim));
        const QString click = runTool("kreadconfig6",
            {"--file", "kdeglobals", "--group", "KDE",
             "--key", "SingleClick"}).trimmed();
        lines.append("Single-click to open: " +
                     (click.isEmpty() ? QString("default") : click));
        actions.append(actionObj("anim-off", "Reduce animations"));
        actions.append(actionObj("anim-on", "Restore animations"));
        actions.append(actionObj("singleclick-on", "Single-click open"));
        actions.append(actionObj("singleclick-off", "Double-click open"));
        actions.append(actionObj("open:kcm_access",
                                 "Screen reader/zoom (Plasma)"));
    } else if (panel == "updates") {
        root["title"] = "Updates";
        lines.append("Debian maintains all packages (trixie / "
                     "trixie-updates / trixie-security).");
        const QString up = runTool("apt",
            {"list", "--upgradable"});
        int count = 0;
        for (const QString &l : up.split('\n', Qt::SkipEmptyParts))
            if (l.contains('/')) ++count;
        lines.append(QString::number(count) +
                     " package update(s) available from last refresh.");
        addLines(up, 8);
        actions.append(actionObj("apt-refresh",
                                 "Refresh package lists (admin)"));
        // AFO branding/code/assets channel (Adrian, 2026-12-25;
        // auto-apply 2026-12-26): checked on startup and every
        // 6 hours, auto-applied without prompting (skips offline);
        // these toggles write the real per-user preference file
        // through afo-branding-update set-pref (opt-out).
        const QString branding = runTool("afo-branding-update",
                                         {"status"});
        const QJsonObject bobj = QJsonDocument::fromJson(
            branding.toUtf8()).object();
        const bool autoCheck =
            bobj.value("auto_check").toString("yes") == "yes";
        const bool notify =
            bobj.value("notify").toString("yes") == "yes";
        const bool autoApply =
            bobj.value("auto_apply").toString("yes") == "yes";
        lines.append("All For One branding/code/assets updates: "
                     "checked on startup and applied automatically "
                     "without prompting (skips if offline; no clean "
                     "ISO reinstall).");
        lines.append(QString("Automatic check: ") +
                     (autoCheck ? "on" : "off"));
        lines.append(QString("Automatic apply: ") +
                     (autoApply ? "on" : "off (prompt first)"));
        lines.append(QString("Update notifications: ") +
                     (notify ? "on" : "off"));
        if (!bobj.value("last_check").toString().isEmpty())
            lines.append("Last branding check: " +
                         bobj.value("last_check").toString());
        const int available = bobj.value("available").toInt(0);
        if (available > 0)
            lines.append(QString::number(available) +
                         " branding/code/asset file(s) ready to apply.");
        actions.append(actionObj(
            autoCheck ? "branding-autocheck-off"
                      : "branding-autocheck-on",
            autoCheck ? "Turn off automatic branding check"
                      : "Turn on automatic branding check"));
        actions.append(actionObj(
            autoApply ? "branding-autoapply-off"
                      : "branding-autoapply-on",
            autoApply ? "Turn off automatic apply (prompt first)"
                      : "Turn on automatic apply"));
        actions.append(actionObj(
            notify ? "branding-notify-off" : "branding-notify-on",
            notify ? "Turn off update notifications"
                   : "Turn on update notifications"));
        actions.append(actionObj("branding-check-now",
                                 "Check for branding updates now"));
        if (available > 0)
            actions.append(actionObj("branding-apply",
                                     "Apply branding update (admin)"));
    } else if (panel == "security") {
        root["title"] = "Security && Firewall";
        lines.append("Firewall: " +
                     runTool("firewall-cmd", {"--state"}).trimmed());
        lines.append("Default zone: " +
                     runTool("firewall-cmd",
                             {"--get-default-zone"}).trimmed());
        for (const QString &unit : {"afo-firewall.service",
                                    "clamav-daemon.service",
                                    "afo-shield-onaccess.service",
                                    "afo-shield-freshclam.timer"})
            lines.append(unit + ": " + runTool("systemctl",
                {"is-active", unit}).trimmed());
        actions.append(actionObj("open-shield", "Open AFO Shield"));
    } else {
        root["title"] = panel;
        lines.append("Unknown category.");
    }
    root["lines"] = lines;
    root["actions"] = actions;
    return QString::fromUtf8(QJsonDocument(root).toJson(QJsonDocument::Compact));
}

bool AfoBackend::systemAction(const QString &panel, const QString &action) {
    Q_UNUSED(panel);
    bool ok = false;
    if (action.startsWith("open:"))
        return openSystemSettings(action.mid(5));
    if (action == "open-shield") {
        for (const QString &p : {QString("/usr/lib/afo/afo-security"),
                                 QString("/usr/local/bin/afo-security")})
            if (QFileInfo::exists(p))
                return QProcess::startDetached(p, {});
        setError("AFO Shield not found on this host.");
        return false;
    }
    if (action == "bt-on") runTool("bluetoothctl", {"power", "on"}, &ok);
    else if (action == "bt-off") runTool("bluetoothctl", {"power", "off"}, &ok);
    else if (action == "bt-scan")
        runTool("bluetoothctl", {"--timeout", "10", "scan", "on"}, &ok);
    else if (action.startsWith("profile:"))
        runTool("powerprofilesctl", {"set", action.mid(8)}, &ok);
    else if (action == "ntp-on")
        runTool("timedatectl", {"set-ntp", "true"}, &ok);
    else if (action == "ntp-off")
        runTool("timedatectl", {"set-ntp", "false"}, &ok);
    else if (action == "anim-off" || action == "anim-on")
        runTool("kwriteconfig6",
                {"--file", "kdeglobals", "--group", "KDE", "--key",
                 "AnimationDurationFactor",
                 action == "anim-off" ? "0" : "1"}, &ok);
    else if (action.startsWith("singleclick-"))
        runTool("kwriteconfig6",
                {"--file", "kdeglobals", "--group", "KDE", "--key",
                 "SingleClick",
                 action.endsWith("on") ? "true" : "false"}, &ok);
    else if (action == "apt-refresh")
        runTool("pkexec", {"apt-get", "update"}, &ok);
    else if (action.startsWith("branding-autocheck-"))
        runTool("afo-branding-update",
                {"set-pref", "--key", "auto_check", "--value",
                 action.endsWith("on") ? "yes" : "no"}, &ok);
    else if (action.startsWith("branding-autoapply-"))
        runTool("afo-branding-update",
                {"set-pref", "--key", "auto_apply", "--value",
                 action.endsWith("on") ? "yes" : "no"}, &ok);
    else if (action.startsWith("branding-notify-"))
        runTool("afo-branding-update",
                {"set-pref", "--key", "notify", "--value",
                 action.endsWith("on") ? "yes" : "no"}, &ok);
    else if (action == "branding-check-now")
        return QProcess::startDetached(
            "afo-branding-update", {"check-notify"});
    else if (action == "branding-apply")
        runTool("pkexec",
                {"afo-branding-update", "apply", "--yes"}, &ok);
    else { setError("Unknown settings action: " + action); return false; }
    return ok;
}
