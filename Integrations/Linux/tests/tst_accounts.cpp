#include "../DesktopController.h"

#include <QFile>
#include <QTemporaryDir>
#include <QtTest>

class AccountActionsTest : public QObject {
    Q_OBJECT
private slots:
    void onlySupportedActionsReachTheTerminal() {
        QTemporaryDir temporary;
        QVERIFY(temporary.isValid());
        const QByteArray originalPath = qgetenv("PATH");
        qputenv("HOME", temporary.path().toUtf8());
        qputenv("XDG_CONFIG_HOME", (temporary.path() + "/config").toUtf8());
        qputenv("PATH", temporary.path().toUtf8());
        const auto writeExecutable = [&](const QString &name, const QByteArray &content) {
            QFile file(temporary.filePath(name));
            if (!file.open(QIODevice::WriteOnly) || file.write(content) != content.size()) return false;
            return file.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        };
        QVERIFY(writeExecutable("gemini", "#!/bin/sh\nexit 0\n"));
        QVERIFY(writeExecutable("agy", "#!/bin/sh\nexit 0\n"));
        QVERIFY(writeExecutable("fake-cli", "#!/bin/sh\nprintf '[]'\n"));
        qputenv("ACCOUNT_TEST_LOG", temporary.filePath("arguments").toUtf8());
        // Make the create-before-write race deterministic, including on fast runners.
        QVERIFY(writeExecutable("xdg-terminal-exec",
            "#!/bin/sh\nexec > \"$ACCOUNT_TEST_LOG\"\n/bin/sleep 0.2\nprintf '%s\\n' \"$@\"\n"));
        DesktopController controller(temporary.filePath("fake-cli"));
        QVERIFY(!controller.accountAction("codex;anything", "login"));
        QVERIFY(!controller.accountAction("codex", "unrecognized"));
        QVERIFY(!QFile::exists(temporary.filePath("arguments")));
        // The shell's redirect creates the log before printf fills it, so wait for the contents,
        // not just the file.
        const auto logged = [&] {
            QFile file(temporary.filePath("arguments"));
            return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
        };
        const auto status = [&](const QString &provider) { return controller.accountStatus().value(provider).toMap(); };
        QVERIFY(controller.accountAction("gemini", "login"));
        QTRY_COMPARE(logged(), QByteArray("--hold\n--\n") + temporary.filePath("gemini").toUtf8() + "\n");
        QCOMPARE(status("gemini").value("result").toString(), QString("started"));
        QVERIFY(QFile::remove(temporary.filePath("arguments")));
        QVERIFY(controller.accountAction("antigravity", "login"));
        QTRY_COMPARE(logged(), QByteArray("--hold\n--\n") + temporary.filePath("agy").toUtf8() + "\n");
        QCOMPARE(status("antigravity").value("result").toString(), QString("started"));
        QVERIFY(QFile::remove(temporary.filePath("arguments")));
        // In-process logout clears local credentials without launching a terminal.
        QVERIFY(controller.accountAction("codex", "logout"));
        QCOMPARE(status("codex").value("action").toString(), QString("logout"));
        QCOMPARE(status("codex").value("result").toString(), QString("signedOut"));
        QVERIFY(!QFile::exists(temporary.filePath("arguments")));
        // A missing CLI is reported per provider instead of through the page-wide config error.
        QVERIFY(QFile::remove(temporary.filePath("gemini")));
        QVERIFY(!controller.accountAction("gemini", "login"));
        QCOMPARE(status("gemini").value("result").toString(), QString("missingCli"));
        QCOMPARE(status("antigravity").value("result").toString(), QString("started"));
        QVERIFY(controller.configError().isEmpty());
        qputenv("PATH", originalPath);
    }
};

QTEST_GUILESS_MAIN(AccountActionsTest)
#include "tst_accounts.moc"
