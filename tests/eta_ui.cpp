// Run with QT_QPA_PLATFORM=offscreen. Only the mock fixture below is invoked.
#include "mainwindow.h"
#include <QApplication>
#include <QElapsedTimer>
#include <QGraphicsProxyWidget>
#include <QGraphicsView>
#include <QLabel>
#include <QTabBar>
#include <QTemporaryDir>
#include <QThread>
#include <QTreeWidget>
#include <QFile>

#define CHECK(expr) do { if (!(expr)) qFatal("Line %d: %s", __LINE__, #expr); } while (0)

static QWidget *canvas(MainWindow &w)
{
    for (auto *item : w.findChild<QGraphicsView *>()->scene()->items())
        if (auto *proxy = qgraphicsitem_cast<QGraphicsProxyWidget *>(item))
            return proxy->widget();
    return nullptr;
}

static void waitForTests(QPushButton *run)
{
    QElapsedTimer timeout;
    timeout.start();
    while (!run->isEnabled() && timeout.elapsed() < 6000) {
        QApplication::processEvents();
        QThread::msleep(10);
    }
    CHECK(run->isEnabled());
}

int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    QTemporaryDir dir;
    CHECK(dir.isValid());
    QFile mock(dir.filePath("sudo"));
    CHECK(mock.open(QFile::WriteOnly));
    mock.write(R"SH(#!/bin/sh
case "$SCENARIO:$*" in
  bad:*eta-core3576/uart.sh) echo '[FAIL] CN3 no response'; echo '[FAIL] CN5 mismatch'; exit 1;;
  bad:*eta-core3576/can.sh) echo "[FAIL] CN1 timeout"; echo "[FAIL] CN2 timeout"; exit 1;;
  first:*eta-core3576/can.sh) echo "[FAIL] CN1 timeout"; exit 1;;
  second:*eta-core3576/can.sh) echo "[FAIL] CN2 timeout"; exit 1;;
  bad:*eta-core3576/fan.sh) echo '[FAIL] PWM'; exit 1;;
esac
exit 0
)SH");
    mock.close();
    CHECK(mock.setPermissions(QFile::ReadOwner | QFile::ExeOwner));
    // Even if the mock cannot start, there is no real sudo on this PATH.
    CHECK(QFile::link("/bin/bash", dir.filePath("bash")));
    qputenv("PATH", dir.path().toUtf8());
    MainWindow w(EtaCore3576Board);
    w.show();
    app.processEvents();
    auto *page = canvas(w);
    CHECK(page);
    auto *table = page->findChild<QTableWidget *>("tableWidget");
    auto *run = page->findChild<QPushButton *>("TestButton");
    auto *tree = page->findChild<QTreeWidget *>("failureList");
    auto *tabs = page->findChild<QTabBar *>("testTabs");
    CHECK(table && run && tree && tabs && tabs->count() == 3);
    CHECK(table->rowCount() == 8);
    QStringList rows = {"USB", "以太网GMAC0", "以太网GMAC1", "UART", "CAN", "M.2", "TFCard", "FAN"};
    for (int i = 0; i < rows.size(); ++i) CHECK(table->item(i, 1)->text() == rows.at(i));
    CHECK(!table->cellWidget(4, 2) && table->item(4, 2)->text() == "自动测试");
    const QStringList commands = {"usb.sh", "eth.sh gmac0", "eth.sh gmac1", "uart.sh",
                                  "can.sh", "m2.sh", "tfcard.sh", "fan.sh"};
    for (int i = 0; i < commands.size(); ++i) {
        CHECK(table->item(i, 1)->data(Qt::UserRole).toString() ==
              "sudo -n bash /opt/armsomtest/shell/eta-core3576/" + commands.at(i));
    }
    auto *fan = table->cellWidget(7, 2);
    CHECK(fan && !fan->isEnabled());
    CHECK(!QPixmap(":/images/eta-core3576.png").isNull());
    if (argc > 1) CHECK(w.grab().save(argv[1]));
    for (QByteArray scenario : {"bad", "first", "second", "good"}) {
        qputenv("SCENARIO", scenario);
        run->click();
        CHECK(!fan->isEnabled());
        waitForTests(run);
        CHECK(fan->isEnabled() == (scenario != "bad"));
        if (scenario == "bad") {
            CHECK(tree->findItems("UART", Qt::MatchExactly).size() == 1);
            CHECK(tree->findItems("UART", Qt::MatchExactly).first()->childCount() == 3);
        }
        if (scenario == "good") {
            CHECK(table->item(4, 3)->text() == "通过");
            CHECK(tree->topLevelItemCount() == 0);
            CHECK(table->item(7, 3)->text() == "等待人工确认");
            auto buttons = fan->findChildren<QPushButton *>();
            CHECK(buttons.size() == 2);
            buttons.last()->click();
            CHECK(tree->topLevelItemCount() == 1);
            buttons.first()->click();
            CHECK(tree->topLevelItemCount() == 0 && table->item(7, 3)->text() == "通过");
        } else {
            CHECK(table->item(4, 3)->text() == "不通过");
            auto items = tree->findItems("CAN", Qt::MatchExactly);
            CHECK(items.size() == 1);
            CHECK(items.first()->childCount() == (scenario == "bad" ? 3 : 2));
            CHECK(items.first()->child(0)->text(0).contains(scenario == "second" ? "CN2" : "CN1"));
        }
    }
    for (int board : {Sige5Board, 2}) {
        MainWindow sige(board);
        auto *legacy = canvas(sige);
        CHECK(legacy->findChild<QTabBar *>("testTabs")->count() == 3);
        auto *rows = legacy->findChild<QTableWidget *>("tableWidget");
        bool foundFan = false;
        for (int row = 0; row < rows->rowCount(); ++row) {
            const auto cmd = rows->item(row, 1)->data(Qt::UserRole).toString();
            CHECK(!cmd.contains("eta-core3576"));
            if (cmd == "sudo -n sh /opt/armsomtest/shell/fan.sh") foundFan = true;
        }
        CHECK(foundFan);
    }
    puts("ETA UI OK (8 rows, four CAN scenarios, multiple UART errors, FAN, retry, aging tab, Sige5 and Sige7 paths)");
}
