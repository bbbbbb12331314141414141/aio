// FileModel.cpp — AFO Files backend implementation.
// Real filesystem work only: QDir/QFile + freedesktop Trash. No mocks.
#include "FileModel.h"

#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QMimeDatabase>
#include <QProcess>
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>
#include <QTextStream>
#include <QUrl>
#include <algorithm>

FileModel::FileModel(QObject *parent)
    : QAbstractListModel(parent)
{
    m_folder = QDir::homePath();
    m_status = tr("Ready.");
    recordHistory(m_folder);
    reload();
}

int FileModel::rowCount(const QModelIndex &parent) const
{
    if (parent.isValid())
        return 0;
    return m_entries.size();
}

QVariant FileModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() < 0 || index.row() >= m_entries.size())
        return QVariant();
    const Entry &e = m_entries.at(index.row());
    switch (role) {
    case NameRole: return e.info.fileName();
    case PathRole: return e.info.absoluteFilePath();
    case IsDirRole: return e.info.isDir();
    case SizeRole: return e.info.isDir() ? QVariant(0) : QVariant(e.info.size());
    case ModifiedRole: return e.info.lastModified();
    case ModifiedTextRole: return formatDate(e.info.lastModified());
    case SizeTextRole: return e.info.isDir() ? QStringLiteral("—") : formatSize(e.info.size());
    case TypeRole: return e.type;
    case Qt::DisplayRole: return e.info.fileName();
    default: return QVariant();
    }
}

QHash<int, QByteArray> FileModel::roleNames() const
{
    return {
        {NameRole, "name"},
        {PathRole, "path"},
        {IsDirRole, "isDir"},
        {SizeRole, "size"},
        {ModifiedRole, "modified"},
        {ModifiedTextRole, "modifiedText"},
        {SizeTextRole, "sizeText"},
        {TypeRole, "type"},
    };
}

void FileModel::setFolder(const QString &path)
{
    navigate(path);
}

void FileModel::setSortKey(const QString &key)
{
    if (key != QLatin1String("name") && key != QLatin1String("size") && key != QLatin1String("date"))
        return;
    if (m_sortKey == key)
        return;
    m_sortKey = key;
    emit sortChanged();
    reload();
}

void FileModel::setSortAscending(bool ascending)
{
    if (m_sortAscending == ascending)
        return;
    m_sortAscending = ascending;
    emit sortChanged();
    reload();
}

void FileModel::setFilter(const QString &text)
{
    if (m_filter == text)
        return;
    m_filter = text;
    emit filterChanged();
    reload();
}

QString FileModel::homePath() const { return QDir::homePath(); }
QString FileModel::documentsPath() const
{
    const QString p = QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation);
    return p.isEmpty() ? QDir::homePath() + QStringLiteral("/Documents") : p;
}
QString FileModel::downloadsPath() const
{
    const QString p = QStandardPaths::writableLocation(QStandardPaths::DownloadLocation);
    return p.isEmpty() ? QDir::homePath() + QStringLiteral("/Downloads") : p;
}
QString FileModel::picturesPath() const
{
    const QString p = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation);
    return p.isEmpty() ? QDir::homePath() + QStringLiteral("/Pictures") : p;
}
QString FileModel::musicPath() const
{
    const QString p = QStandardPaths::writableLocation(QStandardPaths::MusicLocation);
    return p.isEmpty() ? QDir::homePath() + QStringLiteral("/Music") : p;
}
QString FileModel::videosPath() const
{
    const QString p = QStandardPaths::writableLocation(QStandardPaths::MoviesLocation);
    return p.isEmpty() ? QDir::homePath() + QStringLiteral("/Videos") : p;
}

void FileModel::navigate(const QString &path)
{
    QString clean = QDir::cleanPath(path);
    if (clean.isEmpty())
        clean = QDir::homePath();
    QFileInfo info(clean);
    if (!info.isDir()) {
        setStatus(tr("Not a folder: %1").arg(clean));
        return;
    }
    if (clean == m_folder)
        return;
    m_folder = clean;
    recordHistory(m_folder);
    emit folderChanged();
    emit historyChanged();
    reload();
}

void FileModel::recordHistory(const QString &path)
{
    // Drop any "forward" entries, then append.
    while (m_history.size() > m_historyIndex + 1)
        m_history.removeLast();
    m_history.append(path);
    m_historyIndex = m_history.size() - 1;
}

void FileModel::goBack()
{
    if (!canGoBack())
        return;
    --m_historyIndex;
    m_folder = m_history.at(m_historyIndex);
    emit folderChanged();
    emit historyChanged();
    reload();
}

void FileModel::goForward()
{
    if (!canGoForward())
        return;
    ++m_historyIndex;
    m_folder = m_history.at(m_historyIndex);
    emit folderChanged();
    emit historyChanged();
    reload();
}

void FileModel::goUp()
{
    QDir dir(m_folder);
    if (dir.cdUp())
        navigate(dir.absolutePath());
}

void FileModel::goHome()
{
    navigate(QDir::homePath());
}

void FileModel::refresh()
{
    reload();
}

void FileModel::reload()
{
    beginResetModel();
    m_entries.clear();
    QDir dir(m_folder);
    const QFileInfoList infos = dir.entryInfoList(
        QDir::AllEntries | QDir::NoDotAndDotDot | QDir::System, QDir::NoSort);
    for (const QFileInfo &info : infos) {
        if (info.fileName().startsWith(QLatin1Char('.')))
            continue; // hidden files stay hidden
        if (!m_filter.isEmpty()
            && !info.fileName().contains(m_filter, Qt::CaseInsensitive))
            continue;
        m_entries.append({info, typeFor(info)});
    }
    std::sort(m_entries.begin(), m_entries.end(), [this](const Entry &a, const Entry &b) {
        // Directories always first, then the chosen key.
        if (a.info.isDir() != b.info.isDir())
            return a.info.isDir();
        int cmp = 0;
        if (m_sortKey == QLatin1String("size"))
            cmp = (a.info.size() < b.info.size()) ? -1 : (a.info.size() > b.info.size()) ? 1 : 0;
        else if (m_sortKey == QLatin1String("date"))
            cmp = (a.info.lastModified() < b.info.lastModified()) ? -1
                    : (a.info.lastModified() > b.info.lastModified()) ? 1 : 0;
        else
            cmp = QString::compare(a.info.fileName(), b.info.fileName(), Qt::CaseInsensitive);
        if (cmp == 0)
            cmp = QString::compare(a.info.fileName(), b.info.fileName(), Qt::CaseSensitive);
        return m_sortAscending ? cmp < 0 : cmp > 0;
    });
    endResetModel();
    emit countChanged();
}

QString FileModel::typeFor(const QFileInfo &info)
{
    if (info.isDir())
        return QStringLiteral("Folder");
    if (info.isSymLink())
        return QStringLiteral("Symbolic link");
    static QMimeDatabase db;
    const QString comment = db.mimeTypeForFile(info).comment();
    return comment.isEmpty() ? QStringLiteral("File") : comment;
}

QString FileModel::formatSize(qint64 bytes)
{
    if (bytes < 1024)
        return tr("%1 B").arg(bytes);
    const char *units[] = {"KB", "MB", "GB", "TB"};
    double value = bytes;
    int unit = -1;
    while (value >= 1024.0 && unit < 3) {
        value /= 1024.0;
        ++unit;
    }
    return tr("%1 %2").arg(value, 0, 'f', 1).arg(QLatin1String(units[unit]));
}

QString FileModel::formatDate(const QDateTime &dt)
{
    return dt.toString(QStringLiteral("yyyy-MM-dd HH:mm"));
}

void FileModel::setStatus(const QString &message)
{
    m_status = message;
    emit statusChanged();
}

bool FileModel::createFolder(const QString &name)
{
    const QString clean = name.trimmed();
    if (clean.isEmpty() || clean.contains(QLatin1Char('/'))) {
        setStatus(tr("Invalid folder name."));
        return false;
    }
    QDir dir(m_folder);
    if (dir.exists(clean)) {
        setStatus(tr("A folder named “%1” already exists.").arg(clean));
        return false;
    }
    if (!dir.mkdir(clean)) {
        setStatus(tr("Could not create folder “%1”.").arg(clean));
        return false;
    }
    setStatus(tr("Created folder “%1”.").arg(clean));
    reload();
    return true;
}

bool FileModel::renameEntry(const QString &path, const QString &newName)
{
    const QString clean = newName.trimmed();
    if (clean.isEmpty() || clean.contains(QLatin1Char('/'))) {
        setStatus(tr("Invalid name."));
        return false;
    }
    QFileInfo info(path);
    if (!info.exists()) {
        setStatus(tr("No such file: %1").arg(path));
        return false;
    }
    const QString target = info.absoluteDir().absoluteFilePath(clean);
    if (QFile::exists(target)) {
        setStatus(tr("“%1” already exists.").arg(clean));
        return false;
    }
    if (!QFile::rename(path, target)) {
        setStatus(tr("Could not rename “%1”.").arg(info.fileName()));
        return false;
    }
    setStatus(tr("Renamed to “%1”.").arg(clean));
    reload();
    return true;
}

QString FileModel::trashDir()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
        + QStringLiteral("/Trash");
}

bool FileModel::moveToTrash(const QString &path)
{
    const QString base = trashDir();
    QDir().mkpath(base + QStringLiteral("/files"));
    QDir().mkpath(base + QStringLiteral("/info"));
    QFileInfo info(path);
    QString target = uniqueTarget(base + QStringLiteral("/files/") + info.fileName());
    // Same-filesystem rename first; fall back to copy + delete.
    if (!QFile::rename(path, target)) {
        if (!copyRecursively(path, target))
            return false;
        QDir dir(path);
        if (info.isDir()) {
            if (!dir.removeRecursively())
                return false;
        } else if (!QFile::remove(path)) {
            return false;
        }
    }
    const QString infoName = base + QStringLiteral("/info/")
        + QFileInfo(target).fileName() + QStringLiteral(".trashinfo");
    QFile infoFile(infoName);
    if (infoFile.open(QIODevice::WriteOnly | QIODevice::Text)) {
        const QString text = QStringLiteral("[Trash Info]\nPath=%1\nDeletionDate=%2\n")
            .arg(QString::fromUtf8(QUrl::toPercentEncoding(path, QByteArray("/"))),
                 QDateTime::currentDateTime().toString(Qt::ISODate));
        infoFile.write(text.toUtf8());
    }
    return true;
}

bool FileModel::trashEntry(const QString &path)
{
    QFileInfo info(path);
    if (!info.exists()) {
        setStatus(tr("No such file: %1").arg(path));
        return false;
    }
    if (!moveToTrash(path)) {
        setStatus(tr("Could not move “%1” to Trash.").arg(info.fileName()));
        return false;
    }
    setStatus(tr("Moved “%1” to Trash.").arg(info.fileName()));
    reload();
    return true;
}

bool FileModel::deleteEntry(const QString &path)
{
    QFileInfo info(path);
    if (!info.exists()) {
        setStatus(tr("No such file: %1").arg(path));
        return false;
    }
    bool ok = false;
    if (info.isDir() && !info.isSymLink())
        ok = QDir(path).removeRecursively();
    else
        ok = QFile::remove(path);
    if (!ok) {
        setStatus(tr("Could not delete “%1”.").arg(info.fileName()));
        return false;
    }
    setStatus(tr("Deleted “%1”.").arg(info.fileName()));
    reload();
    return true;
}

void FileModel::copyEntries(const QStringList &paths)
{
    m_clipboard = paths;
    m_cut = false;
    emit clipboardChanged();
    setStatus(tr("Copied %1 item(s).").arg(paths.size()));
}

void FileModel::cutEntries(const QStringList &paths)
{
    m_clipboard = paths;
    m_cut = true;
    emit clipboardChanged();
    setStatus(tr("Cut %1 item(s).").arg(paths.size()));
}

void FileModel::clearClipboard()
{
    m_clipboard.clear();
    m_cut = false;
    emit clipboardChanged();
}

QString FileModel::uniqueTarget(const QString &wanted)
{
    if (!QFile::exists(wanted) && !QDir(wanted).exists())
        return wanted;
    QFileInfo info(wanted);
    const QString stem = info.completeBaseName();
    const QString suffix = info.suffix();
    for (int i = 1;; ++i) {
        QString candidate;
        if (info.isDir() || suffix.isEmpty())
            candidate = info.absolutePath() + QStringLiteral("/") + stem
                + QStringLiteral(" (copy %1)").arg(i);
        else
            candidate = info.absolutePath() + QStringLiteral("/") + stem
                + QStringLiteral(" (copy %1).").arg(i) + suffix;
        if (!QFile::exists(candidate) && !QDir(candidate).exists())
            return candidate;
    }
}

bool FileModel::copyRecursively(const QString &src, const QString &dst)
{
    QFileInfo info(src);
    if (info.isDir() && !info.isSymLink()) {
        QDir().mkpath(dst);
        QDirIterator it(src, QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden);
        while (it.hasNext()) {
            it.next();
            if (!copyRecursively(it.filePath(), dst + QStringLiteral("/") + it.fileName()))
                return false;
        }
        return true;
    }
    if (info.isSymLink())
        return QFile::link(info.symLinkTarget(), dst);
    return QFile::copy(src, dst);
}

bool FileModel::pasteEntries()
{
    if (m_clipboard.isEmpty()) {
        setStatus(tr("Clipboard is empty."));
        return false;
    }
    bool ok = true;
    int done = 0;
    for (const QString &src : m_clipboard) {
        QFileInfo info(src);
        if (!info.exists()) {
            ok = false;
            continue;
        }
        const QString target = uniqueTarget(m_folder + QStringLiteral("/") + info.fileName());
        bool itemOk = false;
        if (m_cut) {
            // Move: rename if possible, else copy + delete.
            if (QFile::rename(src, target))
                itemOk = true;
            else if (copyRecursively(src, target)) {
                if (info.isDir() && !info.isSymLink())
                    itemOk = QDir(src).removeRecursively();
                else
                    itemOk = QFile::remove(src);
            }
        } else {
            itemOk = copyRecursively(src, target);
        }
        if (itemOk)
            ++done;
        else
            ok = false;
    }
    if (m_cut)
        clearClipboard();
    setStatus(ok ? tr("Pasted %1 item(s).").arg(done)
                 : tr("Pasted %1 item(s); some items failed.").arg(done));
    reload();
    return ok;
}

bool FileModel::openEntry(const QString &path)
{
    QFileInfo info(path);
    if (info.isDir()) {
        navigate(path);
        return true;
    }
    if (!info.exists()) {
        setStatus(tr("No such file: %1").arg(path));
        return false;
    }
    if (!QDesktopServices::openUrl(QUrl::fromLocalFile(path))) {
        setStatus(tr("No application can open “%1”.").arg(info.fileName()));
        return false;
    }
    setStatus(tr("Opened “%1”.").arg(info.fileName()));
    return true;
}

QVariantMap FileModel::entryAt(int index) const
{
    QVariantMap map;
    if (index < 0 || index >= m_entries.size())
        return map;
    const Entry &e = m_entries.at(index);
    map.insert(QStringLiteral("name"), e.info.fileName());
    map.insert(QStringLiteral("path"), e.info.absoluteFilePath());
    map.insert(QStringLiteral("isDir"), e.info.isDir());
    map.insert(QStringLiteral("size"), e.info.isDir() ? 0 : e.info.size());
    map.insert(QStringLiteral("sizeText"), e.info.isDir() ? QStringLiteral("—") : formatSize(e.info.size()));
    map.insert(QStringLiteral("modifiedText"), formatDate(e.info.lastModified()));
    map.insert(QStringLiteral("type"), e.type);
    return map;
}

int FileModel::indexOfPath(const QString &path) const
{
    const QString clean = QDir::cleanPath(path);
    for (int i = 0; i < m_entries.size(); ++i) {
        if (m_entries.at(i).info.absoluteFilePath() == clean)
            return i;
    }
    return -1;
}

QMap<QString, QString> FileModel::readIniGroup(const QString &filePath,
                                               const QString &group)
{
    QMap<QString, QString> out;
    QFile file(filePath);
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text))
        return out;
    const QString wanted = QStringLiteral("[") + group + QStringLiteral("]");
    bool inGroup = false;
    QTextStream in(&file);
    in.setEncoding(QStringConverter::Utf8);
    while (!in.atEnd()) {
        QString line = in.readLine().trimmed();
        if (line.startsWith(QLatin1Char('['))) {
            inGroup = (line == wanted);
            continue;
        }
        if (!inGroup || line.isEmpty() || line.startsWith(QLatin1Char('#')))
            continue;
        const int eq = line.indexOf(QLatin1Char('='));
        if (eq <= 0)
            continue;
        out.insert(line.left(eq).trimmed(), line.mid(eq + 1).trimmed());
    }
    return out;
}

QList<FileModel::AppEntry> FileModel::loadApplications()
{
    QList<AppEntry> apps;
    QSet<QString> seen;
    // QStandardPaths honours XDG_DATA_HOME / XDG_DATA_DIRS, so user
    // installs win over system ones and the order is deterministic.
    const QStringList dirs = QStandardPaths::standardLocations(
        QStandardPaths::ApplicationsLocation);
    for (const QString &dirPath : dirs) {
        const QDir dir(dirPath);
        if (!dir.exists())
            continue;
        const QFileInfoList files = dir.entryInfoList(
            QStringList() << QStringLiteral("*.desktop"),
            QDir::Files | QDir::Readable, QDir::Name);
        for (const QFileInfo &fi : files) {
            const QString id = fi.fileName();
            if (seen.contains(id))
                continue;
            const QMap<QString, QString> entry = readIniGroup(
                fi.absoluteFilePath(), QStringLiteral("Desktop Entry"));
            if (entry.value(QStringLiteral("Type"),
                            QStringLiteral("Application"))
                        != QStringLiteral("Application"))
                continue;
            if (entry.value(QStringLiteral("Hidden")) == QStringLiteral("true")
                || entry.value(QStringLiteral("NoDisplay")) == QStringLiteral("true"))
                continue;
            const QString name = entry.value(QStringLiteral("Name"));
            const QString exec = entry.value(QStringLiteral("Exec"));
            if (name.isEmpty() || exec.isEmpty())
                continue;
            seen.insert(id);
            AppEntry app;
            app.desktopId = id;
            app.name = name;
            app.exec = exec;
            app.icon = entry.value(QStringLiteral("Icon"));
            app.terminal = entry.value(QStringLiteral("Terminal")) == QStringLiteral("true");
            app.mimeTypes = entry.value(QStringLiteral("MimeType"))
                                 .split(QLatin1Char(';'), Qt::SkipEmptyParts);
            apps.append(app);
        }
    }
    return apps;
}

QStringList FileModel::mimeTypesFor(const QString &path)
{
    static QMimeDatabase db;
    const QMimeType mime = db.mimeTypeForFile(QFileInfo(path));
    QStringList types;
    types.append(mime.name());
    types.append(mime.parentMimeTypes());
    return types;
}

QVariantMap FileModel::appToMap(const AppEntry &app)
{
    QVariantMap map;
    map.insert(QStringLiteral("name"), app.name);
    map.insert(QStringLiteral("desktopId"), app.desktopId);
    map.insert(QStringLiteral("exec"), app.exec);
    map.insert(QStringLiteral("icon"), app.icon);
    map.insert(QStringLiteral("terminal"), app.terminal);
    return map;
}

QVariantMap FileModel::associatedApp(const QString &path) const
{
    QVariantMap empty;
    const QFileInfo info(path);
    if (!info.exists() || info.isDir())
        return empty;
    const QStringList types = mimeTypesFor(path);
    const QList<AppEntry> apps = loadApplications();
    auto handles = [&](const AppEntry &app) {
        for (const QString &t : types)
            if (app.mimeTypes.contains(t))
                return true;
        return false;
    };
    // 1. The user's explicit default from mimeapps.list, if it handles it.
    const QStringList mimeapps = QStandardPaths::locateAll(
        QStandardPaths::ConfigLocation, QStringLiteral("mimeapps.list"));
    for (const QString &listPath : mimeapps) {
        const QMap<QString, QString> defaults = readIniGroup(
            listPath, QStringLiteral("Default Applications"));
        for (const QString &t : types) {
            const QString def = defaults.value(t)
                                    .split(QLatin1Char(';'), Qt::SkipEmptyParts).value(0);
            if (def.isEmpty())
                continue;
            for (const AppEntry &app : apps) {
                if (app.desktopId == def && handles(app))
                    return appToMap(app);
            }
        }
    }
    // 2. Otherwise the first installed handler (user-local first).
    for (const AppEntry &app : apps) {
        if (handles(app))
            return appToMap(app);
    }
    return empty;
}

QVariantList FileModel::openWithCandidates(const QString &path) const
{
    QVariantList out;
    const QFileInfo info(path);
    if (!info.exists() || info.isDir())
        return out;
    const QStringList types = mimeTypesFor(path);
    for (const AppEntry &app : loadApplications()) {
        for (const QString &t : types) {
            if (app.mimeTypes.contains(t)) {
                out.append(appToMap(app));
                break;
            }
        }
    }
    return out;
}

bool FileModel::openWith(const QString &path, const QString &desktopId)
{
    const QFileInfo info(path);
    if (!info.exists() || info.isDir()) {
        setStatus(tr("No such file: %1").arg(path));
        return false;
    }
    const AppEntry *found = nullptr;
    const QList<AppEntry> apps = loadApplications();
    for (const AppEntry &app : apps) {
        if (app.desktopId == desktopId) {
            found = &app;
            break;
        }
    }
    if (!found) {
        setStatus(tr("Unknown application: %1").arg(desktopId));
        return false;
    }
    // Expand the desktop file's Exec line per the Desktop Entry spec:
    // %f/%F = the file, %u/%U = its URL, %c = app name, %k = desktop
    // file path; every other field code is dropped.
    QString exec = found->exec;
    exec.replace(QStringLiteral("%f"), QStringLiteral("\"%1\"").arg(info.absoluteFilePath()));
    exec.replace(QStringLiteral("%F"), QStringLiteral("\"%1\"").arg(info.absoluteFilePath()));
    exec.replace(QStringLiteral("%u"),
                 QUrl::fromLocalFile(info.absoluteFilePath()).toString());
    exec.replace(QStringLiteral("%U"),
                 QUrl::fromLocalFile(info.absoluteFilePath()).toString());
    exec.replace(QStringLiteral("%c"), found->name);
    exec.replace(QStringLiteral("%k"), QStringLiteral(""));
    static const QRegularExpression fieldCode(QStringLiteral("%[a-zA-Z]"));
    exec.remove(fieldCode);
    const QStringList parts = QProcess::splitCommand(exec);
    if (parts.isEmpty()) {
        setStatus(tr("Could not launch “%1”.").arg(found->name));
        return false;
    }
    QString program = parts.first();
    QStringList args = parts.mid(1);
    if (found->terminal) {
        // Terminal apps need a terminal emulator to run in.
        static const char *terminals[] = {"konsole", "gnome-terminal",
                                          "xfce4-terminal", "xterm", "alacritty"};
        QString term;
        for (const char *t : terminals) {
            if (!QStandardPaths::findExecutable(QString::fromLatin1(t)).isEmpty()) {
                term = QString::fromLatin1(t);
                break;
            }
        }
        if (term.isEmpty()) {
            setStatus(tr("“%1” needs a terminal, and none is installed.").arg(found->name));
            return false;
        }
        args = QStringList{QStringLiteral("-e"), program} + args;
        program = term;
    }
    if (!QProcess::startDetached(program, args)) {
        setStatus(tr("Could not launch “%1”.").arg(found->name));
        return false;
    }
    setStatus(tr("Opened “%1” with %2.").arg(info.fileName(), found->name));
    return true;
}

bool FileModel::isDirPath(const QString &path) const
{
    return QFileInfo(path).isDir();
}

QString FileModel::parentPath(const QString &path) const
{
    return QDir(path).absolutePath() == QLatin1String("/")
        ? QStringLiteral("/")
        : QDir::cleanPath(path + QStringLiteral("/.."));
}
