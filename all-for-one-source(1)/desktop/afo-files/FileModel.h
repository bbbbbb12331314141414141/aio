// FileModel.h — AFO Files backend: real filesystem listing + operations.
// Part of All For One (AFO Files). Uses only Qt6 / Debian Qt packages.
// Exposes a QAbstractListModel to QML plus invokable file operations that
// touch the real filesystem (create / rename / trash / delete / copy / move).
#pragma once

#include <QAbstractListModel>
#include <QDateTime>
#include <QFileInfo>
#include <QStringList>

class FileModel : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(QString folder READ folder WRITE setFolder NOTIFY folderChanged)
    Q_PROPERTY(QString sortKey READ sortKey WRITE setSortKey NOTIFY sortChanged)
    Q_PROPERTY(bool sortAscending READ sortAscending WRITE setSortAscending NOTIFY sortChanged)
    Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY filterChanged)
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(bool canGoBack READ canGoBack NOTIFY historyChanged)
    Q_PROPERTY(bool canGoForward READ canGoForward NOTIFY historyChanged)
    Q_PROPERTY(QString status READ status NOTIFY statusChanged)
    Q_PROPERTY(int clipboardCount READ clipboardCount NOTIFY clipboardChanged)
    Q_PROPERTY(bool clipboardIsCut READ clipboardIsCut NOTIFY clipboardChanged)
    Q_PROPERTY(QString homePath READ homePath CONSTANT)
    Q_PROPERTY(QString documentsPath READ documentsPath CONSTANT)
    Q_PROPERTY(QString downloadsPath READ downloadsPath CONSTANT)
    Q_PROPERTY(QString picturesPath READ picturesPath CONSTANT)
    Q_PROPERTY(QString musicPath READ musicPath CONSTANT)
    Q_PROPERTY(QString videosPath READ videosPath CONSTANT)
    Q_PROPERTY(QString rootPath READ rootPath CONSTANT)

public:
    enum Roles {
        NameRole = Qt::UserRole + 1,
        PathRole,
        IsDirRole,
        SizeRole,
        ModifiedRole,
        ModifiedTextRole,
        SizeTextRole,
        TypeRole
    };
    Q_ENUM(Roles)

    explicit FileModel(QObject *parent = nullptr);

    // QAbstractListModel
    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    // Properties
    QString folder() const { return m_folder; }
    void setFolder(const QString &path);
    QString sortKey() const { return m_sortKey; }
    void setSortKey(const QString &key);
    bool sortAscending() const { return m_sortAscending; }
    void setSortAscending(bool ascending);
    QString filter() const { return m_filter; }
    void setFilter(const QString &text);
    int count() const { return m_entries.size(); }
    bool canGoBack() const { return m_historyIndex > 0; }
    bool canGoForward() const { return m_historyIndex >= 0 && m_historyIndex < m_history.size() - 1; }
    QString status() const { return m_status; }
    int clipboardCount() const { return m_clipboard.size(); }
    bool clipboardIsCut() const { return m_cut; }
    QString homePath() const;
    QString documentsPath() const;
    QString downloadsPath() const;
    QString picturesPath() const;
    QString musicPath() const;
    QString videosPath() const;
    QString rootPath() const { return QStringLiteral("/"); }

    // Navigation (invokable from QML)
    Q_INVOKABLE void navigate(const QString &path);
    Q_INVOKABLE void goBack();
    Q_INVOKABLE void goForward();
    Q_INVOKABLE void goUp();
    Q_INVOKABLE void goHome();
    Q_INVOKABLE void refresh();

    // File operations — all act on the real filesystem.
    Q_INVOKABLE bool createFolder(const QString &name);
    Q_INVOKABLE bool renameEntry(const QString &path, const QString &newName);
    Q_INVOKABLE bool trashEntry(const QString &path);      // freedesktop Trash
    Q_INVOKABLE bool deleteEntry(const QString &path);     // permanent, recursive
    Q_INVOKABLE void copyEntries(const QStringList &paths);
    Q_INVOKABLE void cutEntries(const QStringList &paths);
    Q_INVOKABLE bool pasteEntries();                        // into current folder
    Q_INVOKABLE void clearClipboard();
    Q_INVOKABLE bool openEntry(const QString &path);        // dir -> navigate, file -> default app
    Q_INVOKABLE QVariantMap entryAt(int index) const;
    // Row of the entry with this absolute path, or -1. Used by QML to
    // resolve the (stable) selected path back to a row after any reload
    // (sort / filter / create / rename / delete) re-sorts the rows.
    Q_INVOKABLE int indexOfPath(const QString &path) const;

    // Application association, resolved from the real system — never a
    // hardcoded list. associatedApp() is the default app for the file's
    // MIME type (mimeapps.list default, else the first handler found);
    // openWithCandidates() lists every installed handler. Both return an
    // empty map / empty list when nothing handles the file, and the UI
    // must say so honestly ("No associated application").
    Q_INVOKABLE QVariantMap associatedApp(const QString &path) const;
    Q_INVOKABLE QVariantList openWithCandidates(const QString &path) const;
    // Launch path with the app named by desktopId (from
    // openWithCandidates). Returns false when the app or the file is
    // unknown, or when a terminal app has no terminal emulator to run in.
    Q_INVOKABLE bool openWith(const QString &path, const QString &desktopId);
    Q_INVOKABLE bool isDirPath(const QString &path) const;
    Q_INVOKABLE QString parentPath(const QString &path) const;

signals:
    void folderChanged();
    void sortChanged();
    void filterChanged();
    void countChanged();
    void historyChanged();
    void statusChanged();
    void clipboardChanged();

private:
    struct Entry {
        QFileInfo info;
        QString type;
    };

    // One installed application, read from its .desktop file.
    struct AppEntry {
        QString desktopId;   // e.g. "vim.desktop"
        QString name;
        QString exec;
        QString icon;
        bool terminal = false;
        QStringList mimeTypes;
    };
    // All installed apps (user-local first, then system), de-duplicated
    // by desktop file name; hidden / NoDisplay entries are skipped.
    static QList<AppEntry> loadApplications();
    // Minimal .desktop / mimeapps.list reader: QSettings' INI backend
    // truncates values at ';', which would keep only the first MIME
    // type of every app, so these files are parsed line by line.
    static QMap<QString, QString> readIniGroup(const QString &filePath,
                                               const QString &group);
    static QStringList mimeTypesFor(const QString &path);
    static QVariantMap appToMap(const AppEntry &app);

    void reload();
    void setStatus(const QString &message);
    void recordHistory(const QString &path);
    static QString typeFor(const QFileInfo &info);
    static QString formatSize(qint64 bytes);
    static QString formatDate(const QDateTime &dt);
    static bool copyRecursively(const QString &src, const QString &dst);
    static QString uniqueTarget(const QString &wanted);
    static QString trashDir();
    static bool moveToTrash(const QString &path);

    QString m_folder;
    QString m_sortKey = QStringLiteral("name");
    bool m_sortAscending = true;
    QString m_filter;
    QList<Entry> m_entries;
    QStringList m_history;
    int m_historyIndex = -1;
    QString m_status;
    QStringList m_clipboard;
    bool m_cut = false;
};
