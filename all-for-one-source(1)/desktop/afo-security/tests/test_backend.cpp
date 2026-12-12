// test_backend.cpp — QtTest harness for SecurityBackend.
//
// The backend shells out to `dpkg-query`, `systemctl`, `clamscan`,
// `clamdscan`, `freshclam`, `pkexec`, `gzip` and
// `afo-firewall-status`. The tests put fake
// versions of those commands first on PATH, backed by state files in
// a fresh temp dir per test, so nothing on the real system is started,
// stopped, installed or scanned. All AFO state (data dir, database
// dir, system quarantine, clamd.conf, helper dir) is redirected into
// the temp dir through the AFO_SHIELD_* environment variables.
//
// Build and run:
//   ./run.sh   (in this directory)
#include <QtTest>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QTemporaryDir>
#include <memory>

#include "../src/SecurityBackend.h"
#include "fakebin.h"

namespace {
QJsonObject parseJson(const QString &json)
{
    QJsonDocument doc = QJsonDocument::fromJson(json.toUtf8());
    Q_ASSERT(doc.isObject());
    return doc.object();
}

void writeFile(const QString &path, const QByteArray &contents)
{
    QFile f(path);
    Q_ASSERT(f.open(QIODevice::WriteOnly | QIODevice::Text));
    f.write(contents);
    f.close();
}

void writeExecutable(const QString &path, const char *contents)
{
    writeFile(path, contents);
    QFile f(path);
    Q_ASSERT(f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner
                              | QFileDevice::ExeOwner));
}

} // namespace

class TestSecurityBackend : public QObject
{
    Q_OBJECT
private:
    SecurityBackend backend;
    QString origPath;
    QTemporaryDir fakeBinDir;
    QTemporaryDir emptyBinDir;
    std::unique_ptr<QTemporaryDir> stateDir;

    QString statePath(const QString &name) const
    {
        return stateDir->path() + QLatin1Char('/') + name;
    }

    void setPath(const QString &dir)
    {
        qputenv("PATH", (dir + QLatin1Char(':') + origPath).toUtf8());
    }

    void setEnv(const char *name, const QString &value)
    {
        qputenv(name, value.toUtf8());
    }

    void clearEnv(const char *name)
    {
        qunsetenv(name);
    }

private slots:
    void initTestCase()
    {
        origPath = QString::fromUtf8(qgetenv("PATH"));
        QVERIFY(fakeBinDir.isValid());
        QVERIFY(emptyBinDir.isValid());
        writeExecutable(fakeBinDir.path() + "/systemctl", kFakeSystemctl);
        writeExecutable(fakeBinDir.path() + "/dpkg-query", kFakeDpkgQuery);
        writeExecutable(fakeBinDir.path() + "/clamscan", kFakeClamscan);
        writeExecutable(fakeBinDir.path() + "/clamdscan", kFakeClamscan);
        writeExecutable(fakeBinDir.path() + "/freshclam", kFakeFreshclam);
        writeExecutable(fakeBinDir.path() + "/pkexec", kFakePkexec);
        writeExecutable(fakeBinDir.path() + "/gzip", kFakeGzip);
        writeExecutable(fakeBinDir.path() + "/afo-firewall-status",
                        kFakeFirewallStatus);
    }

    void init()
    {
        stateDir = std::make_unique<QTemporaryDir>();
        QVERIFY(stateDir->isValid());
        setEnv("AFO_FAKE_STATE", stateDir->path());
        setEnv("AFO_FAKE_DB_DIR", statePath("db"));
        setEnv("AFO_SHIELD_DATA_DIR", statePath("data"));
        setEnv("AFO_SHIELD_DB_DIR", statePath("db"));
        setEnv("AFO_SHIELD_SYSTEM_QUARANTINE", statePath("sysquar"));
        setEnv("AFO_SHIELD_CLAMD_CONF", statePath("clamd.conf"));
        setEnv("AFO_SHIELD_HELPER_DIR", statePath("helpers"));
        setEnv("AFO_FIREWALL_STATUS_HELPER",
               fakeBinDir.path() + "/afo-firewall-status");
        QDir().mkpath(statePath("db"));
        QDir().mkpath(statePath("helpers"));
        writeFile(statePath("dpkg-installed.txt"),
                  "clamav\nclamav-daemon\nclamav-freshclam\n");
        writeFile(statePath("units-loaded.txt"),
                  "clamav-daemon.service\nafo-shield-onaccess.service\n"
                  "clamav-clamonacc.service\nafo-firewall.service\n");
        writeFile(statePath("kernel-config.txt"),
                  "CONFIG_FANOTIFY=y\n"
                  "CONFIG_FANOTIFY_ACCESS_PERMISSIONS=y\n");
        writeFile(statePath("clamd.conf"),
                  "LocalSocket /run/clamav/clamd.ctl\n"
                  "OnAccessPrevention no\n");
        // The real prevention helper script, copied so the test
        // exercises the shipped script (it calls fake systemctl).
        const QString scriptSrc =
            QFileInfo(QStringLiteral(__FILE__)).absolutePath()
            + QStringLiteral("/../../../system/security/antivirus/scripts/"
                             "afo-shield-set-prevention.sh");
        QVERIFY2(QFile::exists(scriptSrc),
                 qPrintable("helper script missing: " + scriptSrc));
        QVERIFY(QFile::copy(scriptSrc, statePath("helpers")
                                            + "/afo-shield-set-prevention.sh"));
        // Daemon and on-access protection active by default.
        writeFile(statePath("clamav-daemon-active"), "");
        writeFile(statePath("afo-shield-onaccess-active"), "");
        setPath(fakeBinDir.path());
    }

    void cleanup()
    {
        qputenv("PATH", origPath.toUtf8());
        clearEnv("AFO_FAKE_STATE");
        clearEnv("AFO_FAKE_DB_DIR");
        clearEnv("AFO_SHIELD_DATA_DIR");
        clearEnv("AFO_SHIELD_DB_DIR");
        clearEnv("AFO_SHIELD_SYSTEM_QUARANTINE");
        clearEnv("AFO_SHIELD_CLAMD_CONF");
        clearEnv("AFO_SHIELD_HELPER_DIR");
        clearEnv("AFO_FIREWALL_STATUS_HELPER");
        clearEnv("AFO_FIREWALL_RULESET");
    }

    void testNotInstalled()
    {
        // PATH with no commands at all: nothing is found, so every
        // state reads as not-installed / unknown, honestly.
        qputenv("PATH", emptyBinDir.path().toUtf8());
        QJsonObject s = parseJson(backend.checkStatus());
        QVERIFY(!s.value("clamavInstalled").toBool());
        QVERIFY(!s.value("clamdInstalled").toBool());
        QVERIFY(!s.value("freshclamInstalled").toBool());
        QVERIFY(!s.value("clamdActive").toBool());
        QCOMPARE(s.value("onAccessUnitState").toString(),
                 QStringLiteral("unknown"));
        QVERIFY(s.value("message").toString().contains("not installed"));

        QJsonObject sig = parseJson(backend.signatureInfo());
        QVERIFY(!sig.value("available").toBool());
        QCOMPARE(sig.value("ageSeconds").toInt(), -1);

        QJsonObject scan = parseJson(backend.runScan(statePath("db")));
        QVERIFY(!scan.value("ok").toBool());
        QVERIFY(scan.value("message").toString().contains("Neither clamscan nor clamdscan"));
    }

    void testStatusAllRunning()
    {
        QJsonObject s = parseJson(backend.checkStatus());
        QVERIFY(s.value("clamavInstalled").toBool());
        QVERIFY(s.value("clamdInstalled").toBool());
        QVERIFY(s.value("freshclamInstalled").toBool());
        QVERIFY(s.value("clamdscanInstalled").toBool());
        QVERIFY(s.value("clamdActive").toBool());
        QCOMPARE(s.value("clamdUnitState").toString(),
                 QStringLiteral("active"));
        QVERIFY(s.value("onAccessActive").toBool());
        QCOMPARE(s.value("onAccessUnit").toString(),
                 QStringLiteral("afo-shield-onaccess.service"));
        QCOMPARE(s.value("fanotify").toString(), QStringLiteral("yes"));
        QCOMPARE(s.value("prevention").toString(), QStringLiteral("no"));
        QCOMPARE(s.value("engineVersion").toString(),
                 QStringLiteral("1.5.5-test"));
        QVERIFY(s.value("message").toString().contains("on"));
    }

    void testStatusDaemonStopped()
    {
        QFile::remove(statePath("clamav-daemon-active"));
        QFile::remove(statePath("afo-shield-onaccess-active"));
        QJsonObject s = parseJson(backend.checkStatus());
        QVERIFY(!s.value("clamdActive").toBool());
        QVERIFY(!s.value("onAccessActive").toBool());
        QVERIFY(s.value("message").toString().contains("not running"));
    }

    void testStatusOnAccessFallsBackToDebianUnit()
    {
        // AFO unit not loaded; Debian's clamav-clamonacc is.
        writeFile(statePath("units-loaded.txt"),
                  "clamav-daemon.service\nclamav-clamonacc.service\n");
        QFile::remove(statePath("afo-shield-onaccess-active"));
        writeFile(statePath("clamav-clamonacc-active"), "");
        QJsonObject s = parseJson(backend.checkStatus());
        QCOMPARE(s.value("onAccessUnit").toString(),
                 QStringLiteral("clamav-clamonacc.service"));
        QVERIFY(s.value("onAccessActive").toBool());
    }

    void testStatusNoFanotify()
    {
        writeFile(statePath("kernel-config.txt"),
                  "# CONFIG_FANOTIFY is not set\n");
        QJsonObject s = parseJson(backend.checkStatus());
        QCOMPARE(s.value("fanotify").toString(), QStringLiteral("no"));
        QVERIFY(s.value("fanotifyDetail").toString().contains("CONFIG_FANOTIFY"));
    }

    void testSignatureAge()
    {
        writeFile(statePath("db/main.cvd"), "fake-main");
        writeFile(statePath("db/daily.cvd"), "fake-daily");
        // Age both files exactly 2 days.
        const qint64 twoDaysAgo =
            QDateTime::currentSecsSinceEpoch() - 2 * 86400;
        for (const QString &name : {QStringLiteral("main.cvd"),
                                    QStringLiteral("daily.cvd")}) {
            QProcess touch;
            touch.start(QStringLiteral("touch"),
                        {QStringLiteral("-d"),
                         QStringLiteral("@") + QString::number(twoDaysAgo),
                         statePath("db/" + name)});
            QVERIFY(touch.waitForFinished(10000));
            QCOMPARE(touch.exitCode(), 0);
        }
        QJsonObject sig = parseJson(backend.signatureInfo());
        QVERIFY(sig.value("available").toBool());
        QCOMPARE(sig.value("files").toArray().size(), 2);
        const qint64 age = sig.value("ageSeconds").toVariant().toLongLong();
        QVERIFY2(age >= 2 * 86400 - 60 && age <= 2 * 86400 + 60,
                 qPrintable(QString::number(age)));
        QVERIFY(sig.value("ageText").toString().contains("2 days"));
        QCOMPARE(sig.value("dbVersion").toString(),
                 QStringLiteral("28208-test"));
        QCOMPARE(sig.value("engineVersion").toString(),
                 QStringLiteral("1.5.5-test"));
    }

    void testSignatureMissing()
    {
        QJsonObject sig = parseJson(backend.signatureInfo());
        QVERIFY(!sig.value("available").toBool());
        QCOMPARE(sig.value("ageSeconds").toInt(), -1);
        QVERIFY(sig.value("message").toString().contains("No signature"));
    }

    QString makeScanDir(const QString &name, bool withEicar)
    {
        const QString dir = statePath(name);
        QDir().mkpath(dir);
        writeFile(dir + "/clean.txt", "nothing to see here\n");
        if (withEicar) {
            writeFile(dir + "/eicar.txt",
                      "X5O!P%@AP[4\\PZX54(P^)7CC)7}$EICAR-STANDARD-"
                      "ANTIVIRUS-TEST-FILE!$H+H*\n");
        }
        return dir;
    }

    void testScanClean()
    {
        const QString dir = makeScanDir("scan-clean", false);
        QJsonObject r = parseJson(backend.runScan(dir));
        QVERIFY2(r.value("ok").toBool(),
                 qPrintable(r.value("message").toString()));
        QCOMPARE(r.value("exitCode").toInt(), 0);
        QCOMPARE(r.value("scanner").toString(), QStringLiteral("clamdscan"));
        QCOMPARE(r.value("scannedFiles").toInt(), 1);
        QCOMPARE(r.value("infectedFiles").toInt(), 0);
        QVERIFY(r.value("threats").toArray().isEmpty());

        QJsonObject h = parseJson(backend.scanHistory());
        QCOMPARE(h.value("entries").toArray().size(), 1);
        QJsonObject e = h.value("entries").toArray().first().toObject();
        QCOMPARE(e.value("path").toString(), dir);
        QCOMPARE(e.value("infectedFiles").toInt(), 0);
    }

    void testScanInfected()
    {
        const QString dir = makeScanDir("scan-eicar", true);
        QJsonObject r = parseJson(backend.runScan(dir));
        QVERIFY2(r.value("ok").toBool(),
                 qPrintable(r.value("message").toString()));
        QCOMPARE(r.value("exitCode").toInt(), 1);
        QCOMPARE(r.value("scannedFiles").toInt(), 2);
        QCOMPARE(r.value("infectedFiles").toInt(), 1);
        QJsonArray threats = r.value("threats").toArray();
        QCOMPARE(threats.size(), 1);
        QCOMPARE(threats.first().toObject().value("name").toString(),
                 QStringLiteral("Eicar-Test-Signature"));
        QVERIFY(threats.first().toObject().value("path").toString()
                    .endsWith(QStringLiteral("eicar.txt")));

        QJsonObject h = parseJson(backend.scanHistory());
        QJsonObject e = h.value("entries").toArray().first().toObject();
        QCOMPARE(e.value("infectedFiles").toInt(), 1);
        QCOMPARE(e.value("threats").toArray().size(), 1);
    }

    void testScanDaemonDownUsesClamscan()
    {
        QFile::remove(statePath("clamav-daemon-active"));
        const QString dir = makeScanDir("scan-fallback", false);
        QJsonObject r = parseJson(backend.runScan(dir));
        QVERIFY(r.value("ok").toBool());
        QCOMPARE(r.value("scanner").toString(), QStringLiteral("clamscan"));
    }

    void testScanExclusions()
    {
        const QString dir = makeScanDir("scan-excl", true);
        QDir().mkpath(dir + "/skipme");
        writeFile(dir + "/skipme/eicar.txt",
                  "X5O!P%@AP[4\\PZX54(P^)7CC)7}$EICAR-STANDARD-"
                  "ANTIVIRUS-TEST-FILE!$H+H*\n");
        QJsonObject set = parseJson(
            backend.setExclusions({dir + "/skipme"}));
        QVERIFY(set.value("ok").toBool());
        QJsonObject r = parseJson(backend.runScan(dir));
        QVERIFY(r.value("ok").toBool());
        // The excluded eicar.txt is skipped; the top-level one is found.
        QCOMPARE(r.value("infectedFiles").toInt(), 1);
        QCOMPARE(r.value("scannedFiles").toInt(), 2);
    }

    void testScanBadPaths()
    {
        QJsonObject missing = parseJson(
            backend.runScan(statePath("does-not-exist")));
        QVERIFY(!missing.value("ok").toBool());
        QVERIFY(missing.value("message").toString().contains("does not exist"));

        QJsonObject relative = parseJson(backend.runScan("relative/path"));
        QVERIFY(!relative.value("ok").toBool());
        QVERIFY(relative.value("message").toString().contains("absolute"));
    }

    void testQuarantineCycle()
    {
        const QString victim = statePath("victim.txt");
        writeFile(victim, "suspicious content\n");
        QJsonObject q = parseJson(
            backend.quarantineFile(victim, "Eicar-Test-Signature"));
        QVERIFY2(q.value("ok").toBool(),
                 qPrintable(q.value("message").toString()));
        const QString id = q.value("id").toString();
        QVERIFY(!id.isEmpty());
        QVERIFY(!QFile::exists(victim));

        QJsonObject list = parseJson(backend.quarantineList());
        QCOMPARE(list.value("items").toArray().size(), 1);
        QJsonObject item = list.value("items").toArray().first().toObject();
        QCOMPARE(item.value("id").toString(), id);
        QCOMPARE(item.value("originalPath").toString(), victim);
        QCOMPARE(item.value("threat").toString(),
                 QStringLiteral("Eicar-Test-Signature"));
        QCOMPARE(item.value("origin").toString(),
                 QStringLiteral("on-demand"));

        QJsonObject restored = parseJson(backend.quarantineRestore(id));
        QVERIFY2(restored.value("ok").toBool(),
                 qPrintable(restored.value("message").toString()));
        QVERIFY(QFile::exists(victim));
        QCOMPARE(parseJson(backend.quarantineList())
                     .value("items").toArray().size(), 0);

        // Quarantine again, then delete permanently.
        q = parseJson(backend.quarantineFile(victim, "Eicar-Test-Signature"));
        QVERIFY(q.value("ok").toBool());
        QJsonObject deleted = parseJson(
            backend.quarantineDelete(q.value("id").toString()));
        QVERIFY(deleted.value("ok").toBool());
        QVERIFY(!QFile::exists(victim));
        QCOMPARE(parseJson(backend.quarantineList())
                     .value("items").toArray().size(), 0);
    }

    void testQuarantineRestoreRefusesWhenTargetExists()
    {
        const QString victim = statePath("victim2.txt");
        writeFile(victim, "suspicious content\n");
        QJsonObject q = parseJson(
            backend.quarantineFile(victim, "Eicar-Test-Signature"));
        const QString id = q.value("id").toString();
        // Something new occupies the original path.
        writeFile(victim, "a different file now\n");
        QJsonObject restored = parseJson(backend.quarantineRestore(id));
        QVERIFY(!restored.value("ok").toBool());
        QVERIFY(restored.value("message").toString().contains("already exists"));
        // The quarantined file is still there.
        QCOMPARE(parseJson(backend.quarantineList())
                     .value("items").toArray().size(), 1);
    }

    void testQuarantineSystemDirListed()
    {
        // An on-access detection landed in the system quarantine dir.
        QDir().mkpath(statePath("sysquar"));
        writeFile(statePath("sysquar/20261211T000000-bad.bin"),
                  "quarantined by clamonacc\n");
        writeFile(statePath("sysquar/20261211T000000-bad.bin.json"),
                  "{\"originalPath\":\"/home/user/bad.bin\","
                  "\"threat\":\"Win.Test-1\",\"name\":\"bad.bin\","
                  "\"quarantinedAt\":\"2026-12-11T00:00:00Z\"}");
        QJsonObject list = parseJson(backend.quarantineList());
        QCOMPARE(list.value("items").toArray().size(), 1);
        QJsonObject item = list.value("items").toArray().first().toObject();
        QCOMPARE(item.value("origin").toString(),
                 QStringLiteral("on-access"));
        QCOMPARE(item.value("threat").toString(), QStringLiteral("Win.Test-1"));
        QCOMPARE(item.value("originalPath").toString(),
                 QStringLiteral("/home/user/bad.bin"));
    }

    void testExclusionsValidation()
    {
        QJsonObject set = parseJson(backend.setExclusions(
            {"relative/path", "/tmp/a", "/tmp/a", "/tmp/b", "  /tmp/c  "}));
        QVERIFY(set.value("ok").toBool());
        QJsonArray kept = set.value("exclusions").toArray();
        QCOMPARE(kept.size(), 3);
        QCOMPARE(kept.at(0).toString(), QStringLiteral("/tmp/a"));
        QCOMPARE(kept.at(1).toString(), QStringLiteral("/tmp/b"));
        QCOMPARE(kept.at(2).toString(), QStringLiteral("/tmp/c"));

        QJsonObject got = parseJson(backend.exclusions());
        QCOMPARE(got.value("exclusions").toArray().size(), 3);
    }

    void testRealTimeToggle()
    {
        QJsonObject on = parseJson(backend.setRealTimeProtection(true));
        QVERIFY2(on.value("ok").toBool(),
                 qPrintable(on.value("message").toString()));
        QVERIFY(on.value("active").toBool());
        QVERIFY(on.value("command").toString().contains(
            "pkexec systemctl start afo-shield-onaccess.service"));
        QVERIFY(parseJson(backend.checkStatus())
                    .value("onAccessActive").toBool());

        QJsonObject off = parseJson(backend.setRealTimeProtection(false));
        QVERIFY(off.value("ok").toBool());
        QVERIFY(!off.value("active").toBool());
        QVERIFY(!parseJson(backend.checkStatus())
                     .value("onAccessActive").toBool());
    }

    void testUpdateSignatures()
    {
        QJsonObject r = parseJson(backend.updateSignatures());
        QVERIFY2(r.value("ok").toBool(),
                 qPrintable(r.value("message").toString()));
        QCOMPARE(r.value("command").toString(),
                 QStringLiteral("pkexec freshclam"));
        QVERIFY(QFile::exists(statePath("db/daily.cvd")));
        QJsonObject sig = parseJson(backend.signatureInfo());
        QVERIFY(sig.value("available").toBool());
    }

    void testPreventionToggle()
    {
        QJsonObject on = parseJson(backend.setPrevention(true));
        QVERIFY2(on.value("ok").toBool(),
                 qPrintable(on.value("message").toString()));
        QCOMPARE(on.value("prevention").toString(), QStringLiteral("yes"));
        QVERIFY(QFile(statePath("clamd.conf")).exists());
        QFile conf(statePath("clamd.conf"));
        QVERIFY(conf.open(QIODevice::ReadOnly | QIODevice::Text));
        QVERIFY(QString::fromUtf8(conf.readAll())
                    .contains(QStringLiteral("OnAccessPrevention yes")));

        QJsonObject off = parseJson(backend.setPrevention(false));
        QVERIFY(off.value("ok").toBool());
        QCOMPARE(off.value("prevention").toString(), QStringLiteral("no"));
    }

    void testFirewallStatusOff()
    {
        // Fake helper reports the firewall off: no active file.
        QJsonObject fw = parseJson(backend.firewallStatus());
        QVERIFY(!fw.value("enabled").toBool());
        QCOMPARE(fw.value("manager").toString(), QStringLiteral("none"));
        QCOMPARE(fw.value("firewalld").toObject()
                     .value("defaultZone").toString(),
                 QStringLiteral("afo"));
        QVERIFY(fw.value("configuredPolicy").isArray());
        QCOMPARE(fw.value("configuredPolicy").toArray().size(), 1);
    }

    void testFirewallStatusOn()
    {
        writeFile(statePath("afo-firewall-active"), "");
        QJsonObject fw = parseJson(backend.firewallStatus());
        QVERIFY(fw.value("enabled").toBool());
        QCOMPARE(fw.value("manager").toString(),
                 QStringLiteral("firewalld"));
        QVERIFY(fw.value("firewalld").toObject()
                    .value("active").toBool());
        QCOMPARE(fw.value("firewalld").toObject()
                     .value("zoneTarget").toString(),
                 QStringLiteral("DROP"));
    }

    void testFirewallStatusHelperAbsent()
    {
        // No helper anywhere: PATH has no commands and the env
        // override is cleared, so the backend reports the absence
        // honestly in the helper's own JSON shape.
        qputenv("PATH", emptyBinDir.path().toUtf8());
        clearEnv("AFO_FIREWALL_STATUS_HELPER");
        QJsonObject fw = parseJson(backend.firewallStatus());
        QVERIFY(!fw.value("enabled").toBool());
        QCOMPARE(fw.value("manager").toString(), QStringLiteral("none"));
        QVERIFY(!fw.value("firewalld").toObject()
                     .value("installed").toBool());
        QVERIFY(!fw.value("nftables").toObject()
                     .value("installed").toBool());
        QVERIFY(fw.value("message").toString().contains("not installed"));
    }

    void testSetFirewallEnabled()
    {
        QJsonObject on = parseJson(backend.setFirewallEnabled(true));
        QVERIFY2(on.value("ok").toBool(),
                 qPrintable(on.value("message").toString()));
        QVERIFY(on.value("enabled").toBool());
        QVERIFY(on.value("command").toString().contains(
            "pkexec systemctl start afo-firewall.service"));
        QVERIFY(parseJson(backend.firewallStatus())
                    .value("enabled").toBool());

        QJsonObject off = parseJson(backend.setFirewallEnabled(false));
        QVERIFY(off.value("ok").toBool());
        QVERIFY(!off.value("enabled").toBool());
        QVERIFY(!parseJson(backend.firewallStatus())
                     .value("enabled").toBool());
    }

    void testSetFirewallEnabledUnitMissing()
    {
        // Unit not loaded: refuse up front with the fix, and never
        // run the (fake) pkexec command.
        writeFile(statePath("units-loaded.txt"),
                  "clamav-daemon.service\nafo-shield-onaccess.service\n"
                  "clamav-clamonacc.service\n");
        QJsonObject r = parseJson(backend.setFirewallEnabled(true));
        QVERIFY(!r.value("ok").toBool());
        QVERIFY(r.value("message").toString().contains(
            "afo-firewall.service is not installed"));
        QVERIFY(!QFile::exists(statePath("afo-firewall-active")));
    }
};

QTEST_MAIN(TestSecurityBackend)
#include "test_backend.moc"
