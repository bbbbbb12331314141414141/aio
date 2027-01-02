// test_backend.cpp — QtTest harness for the StoreBackend Flatpak and
// Snap paths (checkFlathub/addFlathub/checkSnapd, Flatpak install
// pre-check, Snap install/remove with real state re-query).
//
// The backend shells out to `flatpak`, `snap` and `pkexec`. The tests
// put fake versions of those three commands first on PATH, backed by
// state files in a fresh temp dir per test, so nothing on the real
// system is installed or removed. The fake `pkexec` just runs its
// arguments, standing in for the user approving the prompt.
// The Debian path is only exercised read-only (dpkg-query state
// checks); no real apt install is ever attempted.
//
// Build and run:
//   ./run.sh   (in this directory)
#include <QtTest>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <memory>

#include "../src/StoreBackend.h"
#include "fakebin.h"

namespace {
QJsonObject parseJson(const QString &json)
{
    QJsonDocument doc = QJsonDocument::fromJson(json.toUtf8());
    Q_ASSERT(doc.isObject());
    return doc.object();
}

void writeExecutable(const QString &path, const char *contents)
{
    QFile f(path);
    Q_ASSERT(f.open(QIODevice::WriteOnly | QIODevice::Text));
    f.write(contents);
    f.close();
    Q_ASSERT(f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner
                              | QFileDevice::ExeOwner));
}

} // namespace
class TestStoreBackend : public QObject
{
    Q_OBJECT
private:
    StoreBackend backend;
    QString origPath;
    QTemporaryDir fakeBinDir;
    QTemporaryDir fakeBinNoSnapDir;
    std::unique_ptr<QTemporaryDir> stateDir;

    QString pathWithFakeBin(bool withSnap) const
    {
        const QString fake = withSnap ? fakeBinDir.path()
                                      : fakeBinNoSnapDir.path();
        return fake + QLatin1Char(':') + origPath;
    }

    void setPath(bool withSnap)
    {
        qputenv("PATH", pathWithFakeBin(withSnap).toUtf8());
    }

    void setState()
    {
        qputenv("AFO_FAKE_STATE", stateDir->path().toUtf8());
    }

private slots:
    void initTestCase()
    {
        origPath = QString::fromUtf8(qgetenv("PATH"));
        QVERIFY(fakeBinDir.isValid());
        QVERIFY(fakeBinNoSnapDir.isValid());
        writeExecutable(fakeBinDir.path() + "/flatpak", kFakeFlatpak);
        writeExecutable(fakeBinDir.path() + "/snap", kFakeSnap);
        writeExecutable(fakeBinDir.path() + "/pkexec", kFakePkexec);
        writeExecutable(fakeBinNoSnapDir.path() + "/flatpak", kFakeFlatpak);
        writeExecutable(fakeBinNoSnapDir.path() + "/pkexec", kFakePkexec);
    }

    void init()
    {
        stateDir = std::make_unique<QTemporaryDir>();
        QVERIFY(stateDir->isValid());
        setState();
        setPath(true);
    }

    void cleanup()
    {
        qputenv("PATH", origPath.toUtf8());
    }

    void testCheckFlathubNotConfigured()
    {
        QJsonObject r = parseJson(backend.checkFlathub());
        QVERIFY(r.value("flatpakInstalled").toBool());
        QVERIFY(!r.value("flathubConfigured").toBool());
        QVERIFY(r.value("message").toString().contains("not configured"));
    }

    void testAddFlathubThenInstallFlatpak()
    {
        // Install must refuse up front while the remote is missing.
        QJsonObject refused = parseJson(
            backend.runAction("install", "com.example.App", "Flatpak",
                              "com.example.App"));
        QVERIFY(!refused.value("ok").toBool());
        QVERIFY(refused.value("message").toString().contains("Flathub"));

        // Add the remote (fake pkexec runs the fake flatpak).
        QJsonObject added = parseJson(backend.addFlathub());
        QVERIFY2(added.value("ok").toBool(),
                 qPrintable(added.value("message").toString()));
        QJsonObject after = parseJson(backend.checkFlathub());
        QVERIFY(after.value("flathubConfigured").toBool());

        // Adding again is idempotent.
        QJsonObject again = parseJson(backend.addFlathub());
        QVERIFY(again.value("ok").toBool());
        QVERIFY(again.value("message").toString().contains("already"));

        // Install now works and the state re-query confirms it.
        QJsonObject installed = parseJson(
            backend.runAction("install", "com.example.App", "Flatpak",
                              "com.example.App"));
        QVERIFY2(installed.value("ok").toBool(),
                 qPrintable(installed.value("message").toString()));
        QVERIFY(installed.value("command").toString()
                    .contains("flatpak install --system -y --noninteractive flathub com.example.App"));
        QVERIFY(installed.value("installed").toBool());
        QJsonObject status = parseJson(
            backend.checkStatus("com.example.App", "Flatpak",
                                "com.example.App"));
        QVERIFY(status.value("installed").toBool());
        QCOMPARE(status.value("version").toString(),
                 QStringLiteral("1.2.3-test"));

        // Remove works the same way.
        QJsonObject removed = parseJson(
            backend.runAction("remove", "com.example.App", "Flatpak",
                              "com.example.App"));
        QVERIFY(removed.value("ok").toBool());
        QVERIFY(!removed.value("installed").toBool());
        QJsonObject gone = parseJson(
            backend.checkStatus("com.example.App", "Flatpak",
                                "com.example.App"));
        QVERIFY(!gone.value("installed").toBool());
    }

    void testSpotifyInstallCommandFailureAndFlood()
    {
        QVERIFY(parseJson(backend.addFlathub()).value("ok").toBool());

        // The exact Spotify command Adrian's live install needed:
        // system scope (matching the image's system remote),
        // noninteractive so no prompt can hang the UI.
        QJsonObject installed = parseJson(
            backend.runAction("install", "com.spotify.Client", "Flatpak",
                              "com.spotify.Client"));
        QVERIFY2(installed.value("ok").toBool(),
                 qPrintable(installed.value("message").toString()));
        QCOMPARE(installed.value("command").toString(),
                 QStringLiteral("flatpak install --system -y "
                                "--noninteractive flathub "
                                "com.spotify.Client"));
        QFile log(stateDir->path() + "/log.txt");
        QVERIFY(log.open(QIODevice::ReadOnly | QIODevice::Text));
        const QString logText = QString::fromUtf8(log.readAll());
        QVERIFY(logText.contains(
            "flatpak remote-list --system --columns=name"));
        QVERIFY(logText.contains(
            "flatpak install --system -y --noninteractive flathub "
            "com.spotify.Client"));

        QVERIFY(parseJson(backend.runAction(
                              "remove", "com.spotify.Client", "Flatpak",
                              "com.spotify.Client"))
                    .value("ok")
                    .toBool());

        // A failing install (e.g. no network in the live session)
        // must come back as a visible error, not a dead window.
        QFile fail(stateDir->path() + "/flatpak-fail");
        QVERIFY(fail.open(QIODevice::WriteOnly));
        fail.close();
        QJsonObject failed = parseJson(
            backend.runAction("install", "com.spotify.Client", "Flatpak",
                              "com.spotify.Client"));
        QVERIFY(!failed.value("ok").toBool());
        QVERIFY(!failed.value("installed").toBool());
        QCOMPARE(failed.value("exitCode").toInt(), 1);
        QVERIFY(failed.value("message").toString().contains(
            "network unreachable"));
        QVERIFY(failed.value("message").toString().contains(
            "live session"));
        QVERIFY(QFile::remove(stateDir->path() + "/flatpak-fail"));

        // A verbose download (output far beyond a pipe buffer and
        // the backend's tail cap) still completes.
        QFile flood(stateDir->path() + "/flatpak-flood");
        QVERIFY(flood.open(QIODevice::WriteOnly));
        flood.close();
        QJsonObject flooded = parseJson(
            backend.runAction("install", "com.spotify.Client", "Flatpak",
                              "com.spotify.Client"));
        QVERIFY2(flooded.value("ok").toBool(),
                 qPrintable(flooded.value("message").toString()));
        QVERIFY(flooded.value("stdout").toString().size() <= 4200);
    }

    void testAsyncInstallDoesNotBlockAndRejectsOverlap()
    {
        QVERIFY(parseJson(backend.addFlathub()).value("ok").toBool());
        QFile sleep(stateDir->path() + "/flatpak-sleep");
        QVERIFY(sleep.open(QIODevice::WriteOnly));
        sleep.close();

        QSignalSpy spy(&backend, &StoreBackend::taskFinished);
        QSignalSpy progress(&backend, &StoreBackend::taskProgress);
        QVERIFY(backend.startAction("install", "com.spotify.Client",
                                    "Flatpak", "com.spotify.Client"));
        // Busy while the (sleeping) download runs, and a second
        // task is refused instead of racing the first. The test
        // thread reaching these lines at all proves startAction
        // did not block for the whole install.
        QVERIFY(backend.busy());
        QVERIFY(!backend.startAction("install", "com.example.App",
                                     "Flatpak", "com.example.App"));
        QVERIFY(!backend.startAddFlathub());
        QVERIFY(spy.wait(10000));
        QCOMPARE(spy.count(), 1);
        QVERIFY(!backend.busy());
        QCOMPARE(spy.at(0).at(0).toString(), QStringLiteral("action"));
        QJsonObject result = parseJson(spy.at(0).at(1).toString());
        QVERIFY2(result.value("ok").toBool(),
                 qPrintable(result.value("message").toString()));
        QVERIFY(result.value("installed").toBool());
        // Progress was reported along the way: an initial
        // indeterminate (-1) update, then the percentages parsed
        // from the command's own output.
        QVERIFY(progress.count() >= 2);
        QCOMPARE(progress.at(0).at(1).toInt(), -1);
        bool sawPercent = false;
        for (int i = 0; i < progress.count(); ++i) {
            const int percent = progress.at(i).at(1).toInt();
            if (percent >= 10 && percent <= 100)
                sawPercent = true;
        }
        QVERIFY(sawPercent);
    }

    void testAsyncRefusalIsDeliveredAsTaskFinished()
    {
        // No flathub remote: the refusal arrives via the signal,
        // with the fix in the message, and busy never sticks.
        QSignalSpy spy(&backend, &StoreBackend::taskFinished);
        QVERIFY(backend.startAction("install", "com.spotify.Client",
                                    "Flatpak", "com.spotify.Client"));
        QVERIFY(spy.wait(10000));
        QVERIFY(!backend.busy());
        QJsonObject result = parseJson(spy.at(0).at(1).toString());
        QVERIFY(!result.value("ok").toBool());
        QVERIFY(result.value("message").toString().contains("Flathub"));
    }

    void testCheckSnapdReady()
    {
        QJsonObject r = parseJson(backend.checkSnapd());
        QVERIFY(r.value("snapInstalled").toBool());
        QVERIFY(r.value("snapdResponding").toBool());
        QVERIFY(r.value("message").toString().contains("ready"));
    }

    void testSnapInstallRemove()
    {
        QJsonObject before = parseJson(
            backend.checkStatus("chromium", "Snap", ""));
        QVERIFY(!before.value("installed").toBool());
        QCOMPARE(before.value("state").toString(),
                 QStringLiteral("not-installed"));

        QJsonObject installed = parseJson(
            backend.runAction("install", "chromium", "Snap", ""));
        QVERIFY2(installed.value("ok").toBool(),
                 qPrintable(installed.value("message").toString()));
        QVERIFY(installed.value("command").toString()
                    .contains("pkexec snap install chromium"));
        QVERIFY(installed.value("installed").toBool());

        QJsonObject status = parseJson(
            backend.checkStatus("chromium", "Snap", ""));
        QVERIFY(status.value("installed").toBool());
        QCOMPARE(status.value("version").toString(),
                 QStringLiteral("1.0-test"));

        QJsonObject removed = parseJson(
            backend.runAction("remove", "chromium", "Snap", ""));
        QVERIFY(removed.value("ok").toBool());
        QVERIFY(!removed.value("installed").toBool());
        QJsonObject gone = parseJson(
            backend.checkStatus("chromium", "Snap", ""));
        QVERIFY(!gone.value("installed").toBool());
    }

    void testSnapdMissing()
    {
        // PATH with no `snap` anywhere on it: the fake bin dir only,
        // deliberately not the host PATH (the host may have a real snap).
        qputenv("PATH", fakeBinNoSnapDir.path().toUtf8());
        QJsonObject r = parseJson(backend.checkSnapd());
        QVERIFY(!r.value("snapInstalled").toBool());
        QVERIFY(!r.value("snapdResponding").toBool());

        QJsonObject status = parseJson(
            backend.checkStatus("chromium", "Snap", ""));
        QCOMPARE(status.value("state").toString(),
                 QStringLiteral("unknown"));
        QVERIFY(status.value("message").toString().contains("snapd"));

        QJsonObject refused = parseJson(
            backend.runAction("install", "chromium", "Snap", ""));
        QVERIFY(!refused.value("ok").toBool());
        QVERIFY(refused.value("message").toString().contains("snapd"));
    }

    void testSnapdNotResponding()
    {
        QFile down(stateDir->path() + "/snap-down");
        QVERIFY(down.open(QIODevice::WriteOnly));
        down.close();

        QJsonObject r = parseJson(backend.checkSnapd());
        QVERIFY(r.value("snapInstalled").toBool());
        QVERIFY(!r.value("snapdResponding").toBool());
        QVERIFY(r.value("message").toString().contains("not responding"));

        QJsonObject status = parseJson(
            backend.checkStatus("chromium", "Snap", ""));
        QCOMPARE(status.value("state").toString(),
                 QStringLiteral("unknown"));
        QVERIFY(status.value("message").toString().contains("not running"));
    }

    void testInvalidNames()
    {
        QJsonObject badSnap = parseJson(
            backend.checkStatus("Bad_Name!", "Snap", ""));
        QCOMPARE(badSnap.value("state").toString(),
                 QStringLiteral("unknown"));
        QJsonObject refused = parseJson(
            backend.runAction("install", "Bad_Name!", "Snap", ""));
        QVERIFY(!refused.value("ok").toBool());

        QJsonObject badFlatpak = parseJson(
            backend.checkStatus("x", "Flatpak", "not-an-id"));
        QCOMPARE(badFlatpak.value("state").toString(),
                 QStringLiteral("unknown"));
    }

    void testDebianCheckStatusReadOnly()
    {
        // Read-only dpkg-query checks against the real system.
        QJsonObject installed = parseJson(
            backend.checkStatus("coreutils", "Debian", ""));
        QVERIFY(installed.value("installed").toBool());
        QJsonObject missing = parseJson(
            backend.checkStatus("definitely-not-a-real-package-xyz",
                                "Debian", ""));
        QVERIFY(!missing.value("installed").toBool());
    }
};

QTEST_MAIN(TestStoreBackend)
#include "test_backend.moc"
