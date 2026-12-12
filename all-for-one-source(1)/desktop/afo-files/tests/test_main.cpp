// test_main.cpp — CLI harness for the real FileModel backend.
// Exercises create/rename/copy/move/trash/delete/sort/filter/navigation
// against a fresh temp dir and asserts on disk after every step.
// No GUI: QCoreApplication only. Exit 0 = all checks passed.
#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <cstdio>

#include "../FileModel.h"

static int failures = 0;
static int checks = 0;

static void check(bool ok, const char *what)
{
    ++checks;
    std::printf("[%s] %s\n", ok ? "PASS" : "FAIL", what);
    if (!ok)
        ++failures;
}

static bool writeFile(const QString &path, const QByteArray &data)
{
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly))
        return false;
    f.write(data);
    return true;
}

static void setMTime(const QString &path, const QDateTime &dt)
{
    QFile f(path);
    f.open(QIODevice::ReadOnly);
    f.setFileTime(dt, QFileDevice::FileModificationTime);
}

int main(int argc, char *argv[])
{
    QCoreApplication app(argc, argv);

    // Test-only application associations: point XDG_DATA_HOME /
    // XDG_CONFIG_HOME at temp dirs and register one test .desktop file
    // (a real binary, /bin/true) for audio/mpeg, with a mimeapps.list
    // default. Nothing touches the user's real application dirs.
    // Note: this also redirects GenericDataLocation, so the Trash used
    // by the trash checks below lives in the temp dir too.
    QTemporaryDir xdgData(QDir::tempPath() + QStringLiteral("/afo-files-xdg-data-XXXXXX"));
    QTemporaryDir xdgConfig(QDir::tempPath() + QStringLiteral("/afo-files-xdg-config-XXXXXX"));
    qputenv("XDG_DATA_HOME", xdgData.path().toUtf8());
    qputenv("XDG_CONFIG_HOME", xdgConfig.path().toUtf8());
    QDir().mkpath(xdgData.path() + QStringLiteral("/applications"));
    {
        QFile desktop(xdgData.path() + QStringLiteral("/applications/afo-test-audio.desktop"));
        desktop.open(QIODevice::WriteOnly | QIODevice::Text);
        desktop.write("[Desktop Entry]\nType=Application\nName=AFO Test Audio Player\n"
                      "Exec=/bin/true %F\nTerminal=false\nMimeType=audio/mpeg;\n");
    }
    {
        QFile mimeapps(xdgConfig.path() + QStringLiteral("/mimeapps.list"));
        mimeapps.open(QIODevice::WriteOnly | QIODevice::Text);
        mimeapps.write("[Default Applications]\naudio/mpeg=afo-test-audio.desktop;\n");
    }

    QTemporaryDir tmp(QDir::tempPath() + QStringLiteral("/afo-files-test-XXXXXX"));
    if (!tmp.isValid()) {
        std::printf("[FAIL] could not create temp dir\n");
        return 1;
    }
    const QString base = tmp.path();
    std::printf("temp dir: %s\n", qPrintable(base));

    FileModel model;
    model.navigate(base);
    check(model.folder() == base, "navigate to temp dir");
    check(model.count() == 0, "empty dir lists 0 items");

    // -- create folder ------------------------------------------------------
    check(model.createFolder("Sub"), "createFolder Sub");
    check(QDir(base + "/Sub").exists(), "Sub exists on disk");
    check(!model.createFolder("Sub"), "createFolder duplicate rejected");
    check(!model.createFolder("bad/name"), "createFolder with slash rejected");

    // -- seed files with distinct sizes and mtimes --------------------------
    writeFile(base + "/a.txt", QByteArray("hello"));                 // 5 B
    writeFile(base + "/b.log", QByteArray(200, 'x'));                // 200 B
    writeFile(base + "/c.txt", QByteArray(50, 'y'));                 // 50 B
    setMTime(base + "/a.txt", QDateTime(QDate(2026, 1, 1), QTime(10, 0)));
    setMTime(base + "/b.log", QDateTime(QDate(2026, 1, 3), QTime(10, 0)));
    setMTime(base + "/c.txt", QDateTime(QDate(2026, 1, 2), QTime(10, 0)));
    model.refresh();
    check(model.count() == 4, "4 entries listed (3 files + Sub)");

    // -- sort by name (asc), dirs first -------------------------------------
    model.setSortKey("name");
    model.setSortAscending(true);
    check(model.data(model.index(0, 0), FileModel::NameRole).toString() == "Sub",
          "sort name asc: dir first");
    check(model.data(model.index(1, 0), FileModel::NameRole).toString() == "a.txt",
          "sort name asc: a.txt second");

    // -- sort by size (desc) -------------------------------------------------
    model.setSortKey("size");
    model.setSortAscending(false);
    check(model.data(model.index(1, 0), FileModel::NameRole).toString() == "b.log",
          "sort size desc: b.log (200 B) first among files");
    check(model.data(model.index(3, 0), FileModel::NameRole).toString() == "a.txt",
          "sort size desc: a.txt (5 B) last");

    // -- sort by date (asc) ---------------------------------------------------
    model.setSortKey("date");
    model.setSortAscending(true);
    check(model.data(model.index(1, 0), FileModel::NameRole).toString() == "a.txt",
          "sort date asc: a.txt (Jan 1) first among files");
    check(model.data(model.index(3, 0), FileModel::NameRole).toString() == "b.log",
          "sort date asc: b.log (Jan 3) last");

    // -- filter within current folder -----------------------------------------
    model.setSortKey("name");
    model.setSortAscending(true);
    model.setFilter("txt");
    check(model.count() == 2, "filter 'txt' matches 2 files");
    model.setFilter("TXT");
    check(model.count() == 2, "filter is case-insensitive");
    model.setFilter("zzz");
    check(model.count() == 0, "filter 'zzz' matches nothing");
    model.setFilter("");

    // -- selection sync: the selected PATH is the stable identity -----------
    // Regression test for the preview bug: Pictures was selected (row 2),
    // then creating a folder re-sorted the rows, so the stale row index
    // pointed at Music while the details snapshot still said Pictures.
    // QML now stores the selected path and re-derives row + details via
    // indexOfPath() after every reload; this asserts the backend half.
    check(model.createFolder("Alpha"), "create folder Alpha for selection test");
    // Entries now (name sort, dirs first): Alpha, Sub, a.txt, b.log, c.txt
    check(model.indexOfPath(base + "/Sub") == 1, "indexOfPath finds Sub at row 1");
    const QString selectedPath = base + "/Sub";
    check(model.entryAt(model.indexOfPath(selectedPath)).value("name").toString() == "Sub",
          "entryAt(indexOfPath) resolves the selected path");
    check(model.createFolder("Aardvark"), "create folder Aardvark (sorts before Alpha)");
    check(model.indexOfPath(selectedPath) == 2,
          "selected path still resolves after an insert re-sorts rows");
    check(model.entryAt(model.indexOfPath(selectedPath)).value("name").toString() == "Sub",
          "details still describe the selected item after re-sort");
    check(model.indexOfPath(base + "/NoSuch") == -1, "indexOfPath returns -1 for missing path");
    check(model.entryAt(-1).isEmpty(), "entryAt(-1) is empty");
    check(model.deleteEntry(base + "/Alpha"), "remove Alpha");
    check(model.deleteEntry(base + "/Aardvark"), "remove Aardvark");

    // -- application association (real system resolution) -------------------
    // The test-only .desktop file (registered above via temp XDG dirs)
    // is the default handler for audio/mpeg; nothing is hardcoded in
    // FileModel — it reads mimeapps.list + installed .desktop files.
    check(writeFile(base + "/song.mp3", QByteArray("fake mp3")), "seed song.mp3");
    // Binary content + unknown extension: application/octet-stream, which
    // no installed app on this host handles. (Plain-text content would
    // sniff as text/plain and match Vim — the "unhandled" case must be
    // genuinely unhandled.)
    check(writeFile(base + "/weird.abcxyz",
                    QByteArray("\x00\x01\x02\x03\xff\xfe", 6)),
          "seed weird.abcxyz");
    model.refresh();
    check(model.associatedApp(base + "/song.mp3").value("name").toString()
              == "AFO Test Audio Player",
          "associatedApp resolves the mimeapps.list default for mp3");
    {
        const QVariantList candidates = model.openWithCandidates(base + "/song.mp3");
        bool found = false;
        for (const QVariant &c : candidates)
            if (c.toMap().value("desktopId").toString() == "afo-test-audio.desktop")
                found = true;
        check(found, "openWithCandidates lists the test audio player");
    }
    check(model.openWith(base + "/song.mp3", "afo-test-audio.desktop"),
          "openWith launches the associated app");
    check(!model.openWith(base + "/song.mp3", "no-such-app.desktop"),
          "openWith rejects an unknown desktop id");
    check(model.associatedApp(base + "/weird.abcxyz").isEmpty(),
          "associatedApp is empty for an unhandled type (honest 'none')");
    check(model.openWithCandidates(base + "/weird.abcxyz").isEmpty(),
          "openWithCandidates is empty for an unhandled type");
    check(model.associatedApp(base + "/Sub").isEmpty(),
          "associatedApp is empty for a folder");
    check(model.deleteEntry(base + "/song.mp3"), "remove test song.mp3");
    check(model.deleteEntry(base + "/weird.abcxyz"), "remove test weird file");

    // -- rename ----------------------------------------------------------------
    check(model.renameEntry(base + "/a.txt", "renamed.txt"), "rename a.txt");
    check(QFile::exists(base + "/renamed.txt") && !QFile::exists(base + "/a.txt"),
          "rename visible on disk");
    check(!model.renameEntry(base + "/renamed.txt", "b.log"),
          "rename onto existing name rejected");

    // -- copy/paste (same folder -> unique ' (copy N)' name) -------------------
    model.copyEntries(QStringList{base + "/renamed.txt"});
    check(model.clipboardCount() == 1 && !model.clipboardIsCut(), "copy to clipboard");
    check(model.pasteEntries(), "paste copy");
    check(QFile::exists(base + "/renamed (copy 1).txt"), "pasted copy exists on disk");
    check(QFile::exists(base + "/renamed.txt"), "original still exists after copy-paste");

    // -- cut/paste (move into Sub) ----------------------------------------------
    model.navigate(base + "/Sub");
    check(model.folder().endsWith("/Sub"), "navigate into Sub");
    model.cutEntries(QStringList{base + "/c.txt"});
    check(model.clipboardIsCut(), "cut flag set");
    check(model.pasteEntries(), "paste move into Sub");
    check(QFile::exists(base + "/Sub/c.txt") && !QFile::exists(base + "/c.txt"),
          "cut-paste moved file on disk");
    check(model.clipboardCount() == 0, "clipboard cleared after move");

    // -- history: back / forward / up --------------------------------------------
    model.goBack();
    check(model.folder() == base, "goBack returns to base");
    model.goForward();
    check(model.folder().endsWith("/Sub"), "goForward returns to Sub");
    model.goUp();
    check(model.folder() == base, "goUp returns to base");
    check(model.canGoBack(), "canGoBack true after navigation");

    // -- open a directory navigates ----------------------------------------------
    check(model.openEntry(base + "/Sub"), "openEntry on dir navigates");
    check(model.folder().endsWith("/Sub"), "openEntry dir landed in Sub");
    model.navigate(base);

    // -- trash ----------------------------------------------------------------------
    check(model.trashEntry(base + "/b.log"), "trash b.log");
    check(!QFile::exists(base + "/b.log"), "trashed file gone from folder");
    const QString trashBase = QStandardPaths::writableLocation(
        QStandardPaths::GenericDataLocation) + "/Trash";
    check(QFile::exists(trashBase + "/files/b.log"), "trashed file in Trash/files");
    check(QFile::exists(trashBase + "/info/b.log.trashinfo"), "trashinfo written");
    // Clean the test file out of the user's real Trash again.
    QFile::remove(trashBase + "/files/b.log");
    QFile::remove(trashBase + "/info/b.log.trashinfo");

    // -- permanent delete -------------------------------------------------------------
    check(model.deleteEntry(base + "/renamed (copy 1).txt"), "permanent delete copy");
    check(!QFile::exists(base + "/renamed (copy 1).txt"), "deleted file gone from disk");
    model.refresh();
    check(model.count() == 2, "2 entries remain (Sub + renamed.txt)");

    std::printf("%d checks, %d failures\n", checks, failures);
    return failures == 0 ? 0 : 1;
}
