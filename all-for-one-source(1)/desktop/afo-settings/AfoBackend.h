#pragma once

// AfoBackend — C++ bridge between Main.qml and the host system.
//
// Exposed to QML as the context property `afoBackend`. It provides:
//   * a plain key=value config file at ~/.config/afo/settings.conf
//   * the real wallpaper list from desktop/afo-brand/wallpapers/
//   * real system info by running system/afo-info/afo-info.py --json
//     through QProcess
//   * launching the real Plasma System Settings modules (kcmshell6)
//     where they exist, and applying a wallpaper through
//     plasma-apply-wallpaperimage where it exists.
//
// It never touches Debian packages and never writes outside the user's
// own config directory and the temp import staging area.

#include <QMap>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantList>

class AfoBackend : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString configPath READ configPath CONSTANT)
    Q_PROPERTY(QString wallpaperDir READ wallpaperDir CONSTANT)
    Q_PROPERTY(QString afoInfoPath READ afoInfoPath CONSTANT)
    Q_PROPERTY(bool afoInfoAvailable READ afoInfoAvailable CONSTANT)
    Q_PROPERTY(bool plasmaSettingsAvailable READ plasmaSettingsAvailable CONSTANT)
    Q_PROPERTY(bool autotest READ autotest CONSTANT)

public:
    explicit AfoBackend(QObject *parent = nullptr);

    QString configPath() const { return m_configPath; }
    QString wallpaperDir() const { return m_wallpaperDir; }
    QString afoInfoPath() const { return m_afoInfoPath; }
    bool afoInfoAvailable() const { return !m_afoInfoPath.isEmpty(); }
    bool plasmaSettingsAvailable() const;
    bool autotest() const;

    Q_INVOKABLE QString configValue(const QString &key, const QString &defaultValue) const;
    Q_INVOKABLE void setConfigValue(const QString &key, const QString &value);
    Q_INVOKABLE QVariantList listWallpapers() const;
    Q_INVOKABLE QString runAfoInfo() const;
    Q_INVOKABLE bool openSystemSettings(const QString &module);
    Q_INVOKABLE bool applyWallpaper(const QString &fileUrl);
    // Appearance (AFO themes): switch the whole desktop between the
    // AFO Dark and AFO Light themes -- AFODark/AFOLight color scheme
    // (plasma-apply-colorscheme), matching Plasma desktop theme
    // (plasma-apply-desktoptheme), KSplash splash, icon theme and
    // look-and-feel package id (kwriteconfig6). Deliberately NOT
    // plasma-apply-lookandfeel: that would also reset the panel
    // layout and wallpaper, which a dark/light toggle must not do.
    Q_INVOKABLE bool applyAppearance(bool dark);
    // Network (NetworkManager via nmcli) + Sound (PipeWire/Pulse via
    // pactl), 2026-12-24: real in-app controls, statuses from the
    // system, no placeholders. JSON strings for QML.
    Q_INVOKABLE QString networkStatus();
    Q_INVOKABLE bool networkAction(const QString &action,
                                   const QString &arg,
                                   const QString &password);
    Q_INVOKABLE QString soundStatus();
    Q_INVOKABLE bool soundAction(const QString &action, int value);
    // Detailed Plasma-like categories (2026-12-24): display,
    // bluetooth, power, users, datetime, accessibility, updates,
    // security. Real backends only (kscreen-doctor, bluetoothctl,
    // powerprofilesctl/upower, getent, timedatectl/localectl,
    // kreadconfig6/kwriteconfig6, apt, firewall-cmd/systemctl);
    // JSON {title, lines[], actions[{id,label}]}; actions are a
    // fixed allowlist in systemAction, never arbitrary commands.
    Q_INVOKABLE QString systemStatus(const QString &panel);
    Q_INVOKABLE bool systemAction(const QString &panel,
                                  const QString &action);
    Q_PROPERTY(QString lastError READ lastError NOTIFY lastErrorChanged)
    QString lastError() const { return m_lastError; }
signals:
    void lastErrorChanged();

private:
    QMap<QString, QString> readConfig(QStringList *orderOut = nullptr) const;
    void writeConfig(const QMap<QString, QString> &values, const QStringList &order) const;

    static QString findBrandDir();
    static QString findAfoInfo();

    QString m_configPath;
    QString m_wallpaperDir;
    QString m_afoInfoPath;
    QString m_lastError;
    void setError(const QString &e) {
        if (m_lastError != e) { m_lastError = e; emit lastErrorChanged(); }
    }
    QString runTool(const QString &program, const QStringList &args,
                    bool *ok = nullptr);
};
