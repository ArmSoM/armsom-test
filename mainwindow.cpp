#include "mainwindow.h"
#include "ui_mainwindow.h"
#include "testthread.h"
#include "agingwidget.h"
#include "failurepage.h"
#include <QTabBar>
#include <QMenu>
#include <QHBoxLayout>
#include <QCloseEvent>
#include <QGraphicsProxyWidget>
#include <QGraphicsScene>
#include <QGraphicsView>

#include <QFile>
#include <QDebug>
#include <QTableWidgetItem>
#include <QBrush>
#include <QColor>

// --- 板卡型号获取与配置 ---
int getBoardCondition()
{
    QFile file("/proc/device-tree/compatible");
    if (!file.open(QIODevice::ReadOnly)) {
        qWarning() << "无法读取设备树文件，使用默认条件";
        return -1;
    }

    QByteArray data = file.readAll();
    file.close();

    // Allwinner Sige6 may use "armsom,sige6" without a Rockchip SoC prefix.
    // Check every compatible entry before the legacy SoC-prefix parsing.
    for (const QByteArray &entry : data.split('\0')) {
        if (entry == "eta,core3576") return EtaCore3576Board;
        const QString compatibleId = QString::fromUtf8(entry).trimmed().section(',', -1);
        if (compatibleId == "rk3576-armsom-sige5" || compatibleId == "rk3588-armsom-sige5")
            return Sige5Board;
        if (compatibleId == "rk3528-armsom-sige1" || compatibleId == "rk3588-armsom-sige1"
                || compatibleId == "armsom-sige1") return Sige1Board;
        if (compatibleId == "rk3588-armsom-aim7-io" || compatibleId == "armsom-aim7-io") return 7;
        if (compatibleId == "sige6" || compatibleId == "armsom-sige6"
                || compatibleId.endsWith("-sige6")) {
            return 4;
        }
    }

    QString firstCompatible = QString::fromUtf8(data.split('\0').first());
    QString boardId;

    if (firstCompatible.contains(',')) {
        QString afterComma = firstCompatible.section(',', 1);
        boardId = afterComma.section('-', 1);
    } else {
        boardId = firstCompatible;
    }

    qDebug() << "解析得到的 BOARD_ID:" << boardId;

    if (boardId == "armsom-cm5-io") {
        return 1;
    } else if (boardId == "armsom-sige7") {
        return 2;
    } else if (boardId == "armsom-p2pro") {
        return 3;
    } else if (boardId == "sige6" || boardId == "armsom-sige6") {
        return 4;
    } else if (boardId == "armsom-sige7s") {
        return 5;
    } else if (boardId == "armsom-cm7s-io") {
        return 6;
    } else {
        return 0;
    }
}

static const QString etaShellDir = QStringLiteral("/opt/armsomtest/shell/eta-core3576/");

QList<TestItem> getTestListByBoard(int condition)
{
    QList<TestItem> items;

    switch (condition) {
        case EtaCore3576Board: {
            const QString run = QStringLiteral("sudo -n bash ") + etaShellDir;
            items = {
                {"USB", AUTO_TEST, run + "usb.sh", nullptr, nullptr},
                {"以太网GMAC0", AUTO_TEST, run + "eth.sh gmac0", nullptr, nullptr},
                {"以太网GMAC1", AUTO_TEST, run + "eth.sh gmac1", nullptr, nullptr},
                {"UART", AUTO_TEST, run + "uart.sh", nullptr, nullptr},
                {"CAN", AUTO_TEST, run + "can.sh", nullptr, nullptr},
                {"M.2", AUTO_TEST, run + "m2.sh", nullptr, nullptr},
                {"TFCard", AUTO_TEST, run + "tfcard.sh", nullptr, nullptr},
                {"FAN", FAN_TEST, run + "fan.sh", nullptr, nullptr}
            };
            break;
        }
        case 1: // armsom-cm5-io
            items = {
                {"USB测试",      AUTO_TEST,   "sudo sh /opt/armsomtest/shell/usb.sh",    nullptr, nullptr},
                {"网口测试",     AUTO_TEST,   "sudo sh /opt/armsomtest/shell/eth.sh",    nullptr, nullptr},
                {"WIFI测试",     AUTO_TEST,   "sudo sh /opt/armsomtest/shell/wifi.sh",   nullptr, nullptr},
                {"BT测试",       AUTO_TEST,   "sudo sh /opt/armsomtest/shell/bt.sh",     nullptr, nullptr},
                {"RTC测试",      AUTO_TEST,   "sudo sh /opt/armsomtest/shell/rtc.sh",    nullptr, nullptr},
                {"TFCARD测试",   AUTO_TEST,   "sudo sh /opt/armsomtest/shell/tfcard.sh",  nullptr, nullptr},
                {"M.2接口测试",  AUTO_TEST,   "sudo sh /opt/armsomtest/shell/m2.sh",      nullptr, nullptr},
                {"Camera测试",   AUTO_TEST,   "sudo sh /opt/armsomtest/shell/camera.sh",  nullptr, nullptr},
                {"音频测试",     AUTO_TEST, "sudo sh /opt/armsomtest/shell/audio.sh",nullptr, nullptr},
                {"MIPI屏测试",   MANUAL_TEST, "", SLOT(on_mipipass_clicked()),   nullptr},
                {"40PIN测试",    MANUAL_TEST, "", SLOT(on_gpiopass_clicked()),    nullptr}
            };
            break;

        case 2: // armsom-sige7
            items = {
                {"USB测试", AUTO_TEST, "sudo -n sh /opt/armsomtest/shell/usb.sh", nullptr, nullptr},
                {"网口0", AUTO_TEST, "sudo -n sh /opt/armsomtest/shell/eth.sh 0", nullptr, nullptr},
                {"网口1", AUTO_TEST, "sudo -n sh /opt/armsomtest/shell/eth.sh 1", nullptr, nullptr},
                {"Wi-Fi测试", AUTO_TEST, "sudo -n sh /opt/armsomtest/shell/wifi.sh", nullptr, nullptr},
                {"BT测试", AUTO_TEST, "sudo -n sh /opt/armsomtest/shell/bt.sh", nullptr, nullptr},
                {"RTC测试", AUTO_TEST, "sudo -n sh /opt/armsomtest/shell/rtc.sh", nullptr, nullptr},
                {"TFCARD测试", AUTO_TEST, "sudo -n sh /opt/armsomtest/shell/tfcard.sh", nullptr, nullptr},
                {"M.2接口测试", AUTO_TEST, "sudo -n sh /opt/armsomtest/shell/m2.sh", nullptr, nullptr},
                {"Camera测试", AUTO_TEST, "sudo -n sh /opt/armsomtest/shell/camera.sh", nullptr, nullptr},
                {"FAN测试", FAN_TEST, "sudo -n sh /opt/armsomtest/shell/fan.sh", nullptr, nullptr},
                {"音频测试", AUDIO_TEST, "sudo -n sh /opt/armsomtest/shell/audio.sh", nullptr, nullptr},
                {"40PIN测试", MANUAL_TEST, "", SLOT(on_gpiopass_clicked()), nullptr}
            };
            break;
        case 4: // armsom-sige6
            items = {
                {"USB测试",      AUTO_TEST,   "sudo sh /opt/armsomtest/shell/usb.sh",    nullptr, nullptr},
                {"网口测试",     AUTO_TEST,   "sudo sh /opt/armsomtest/shell/eth.sh",    nullptr, nullptr},
                {"WIFI测试",     AUTO_TEST,   "sudo sh /opt/armsomtest/shell/wifi.sh",   nullptr, nullptr},
                {"BT测试",       AUTO_TEST,   "sudo sh /opt/armsomtest/shell/bt.sh",     nullptr, nullptr},
                {"RTC测试",      AUTO_TEST,   "sudo sh /opt/armsomtest/shell/rtc.sh",    nullptr, nullptr},
                {"M.2接口测试",  AUTO_TEST,   "sudo sh /opt/armsomtest/shell/m2.sh",      nullptr, nullptr},
                {"Camera测试",   AUTO_TEST,   "sudo sh /opt/armsomtest/shell/camera.sh",  nullptr, nullptr},
                {"TFCARD测试",   AUTO_TEST,   "sudo sh /opt/armsomtest/shell/tfcard.sh",  nullptr, nullptr},
                {"音频测试",     AUTO_TEST,   "sudo sh /opt/armsomtest/shell/audio.sh", nullptr, nullptr},
                {"40PIN测试",    MANUAL_TEST, "", SLOT(on_gpiopass_clicked()),    nullptr}
            };
            break;
        case 5: // armsom-sige7s
            items = {
                {"USB测试",      AUTO_TEST,   "sudo sh /opt/armsomtest/shell/usb.sh",    nullptr, nullptr},
                {"网口测试",     AUTO_TEST,   "sudo sh /opt/armsomtest/shell/eth.sh",    nullptr, nullptr},
                {"WIFI测试",     AUTO_TEST,   "sudo sh /opt/armsomtest/shell/wifi.sh",   nullptr, nullptr},
                {"BT测试",       AUTO_TEST,   "sudo sh /opt/armsomtest/shell/bt.sh",     nullptr, nullptr},
                {"RTC测试",      AUTO_TEST,   "sudo sh /opt/armsomtest/shell/rtc.sh",    nullptr, nullptr},
                {"Camera测试",   AUTO_TEST,   "sudo sh /opt/armsomtest/shell/camera.sh",  nullptr, nullptr},
                {"TFCARD测试",   AUTO_TEST,   "sudo sh /opt/armsomtest/shell/tfcard.sh",  nullptr, nullptr},
                {"音频测试",     AUTO_TEST,   "sudo sh /opt/armsomtest/shell/audio.sh", nullptr, nullptr},
                {"40PIN测试",    MANUAL_TEST, "", SLOT(on_gpiopass_clicked()),    nullptr}
            };
            break;
        case 6: // armsom-cm7s-io
            items = {
                {"USB测试",      AUTO_TEST,   "sudo sh /opt/armsomtest/shell/usb.sh",    nullptr, nullptr},
                {"网口测试",     AUTO_TEST,   "sudo sh /opt/armsomtest/shell/eth.sh",    nullptr, nullptr},
                {"RTC测试",      AUTO_TEST,   "sudo sh /opt/armsomtest/shell/rtc.sh",    nullptr, nullptr},
                {"M.2接口测试",  AUTO_TEST,   "sudo sh /opt/armsomtest/shell/m2.sh",      nullptr, nullptr},
                {"Camera测试",   AUTO_TEST,   "sudo sh /opt/armsomtest/shell/camera.sh",  nullptr, nullptr},
                {"TFCARD测试",   AUTO_TEST,   "sudo sh /opt/armsomtest/shell/tfcard.sh",  nullptr, nullptr},
                {"音频测试",     AUTO_TEST,   "sudo sh /opt/armsomtest/shell/audio.sh", nullptr, nullptr},
                {"40PIN测试",    MANUAL_TEST, "", SLOT(on_gpiopass_clicked()),    nullptr}
            };
            break;
        case 7: // armsom-aim7-io: GPIO is started separately by the operator.
            items = {
                {"USB测试", AUTO_TEST, "sudo sh /opt/armsomtest/shell/usb.sh", nullptr, nullptr},
                {"网口测试", AUTO_TEST, "sudo sh /opt/armsomtest/shell/eth.sh", nullptr, nullptr},
                {"RTC测试", AUTO_TEST, "sudo sh /opt/armsomtest/shell/rtc.sh", nullptr, nullptr},
                {"M.2接口测试", AUTO_TEST, "sudo sh /opt/armsomtest/shell/m2.sh", nullptr, nullptr},
                {"Camera测试", AUTO_TEST, "sudo sh /opt/armsomtest/shell/camera.sh", nullptr, nullptr},
                {"TFCARD测试", AUTO_TEST, "sudo sh /opt/armsomtest/shell/tfcard.sh", nullptr, nullptr},
                {"音频测试", AUTO_TEST, "sudo sh /opt/armsomtest/shell/audio.sh", nullptr, nullptr},
                {"40PIN测试", MANUAL_TEST, "", SLOT(on_gpiopass_clicked()), nullptr}
            };
            break;
        case Sige5Board:
            items = {
                {"USB测试", AUTO_TEST, "sudo -n sh /opt/armsomtest/shell/usb.sh", nullptr, nullptr},
                {"网口0", AUTO_TEST, "sudo -n sh /opt/armsomtest/shell/eth.sh 0", nullptr, nullptr},
                {"网口1", AUTO_TEST, "sudo -n sh /opt/armsomtest/shell/eth.sh 1", nullptr, nullptr},
                {"Wi-Fi测试", AUTO_TEST, "sudo -n sh /opt/armsomtest/shell/wifi.sh", nullptr, nullptr},
                {"BT测试", AUTO_TEST, "sudo -n sh /opt/armsomtest/shell/bt.sh", nullptr, nullptr},
                {"RTC测试", AUTO_TEST, "sudo -n sh /opt/armsomtest/shell/rtc.sh", nullptr, nullptr},
                {"TFCARD测试", AUTO_TEST, "sudo -n sh /opt/armsomtest/shell/tfcard.sh", nullptr, nullptr},
                {"M.2接口测试", AUTO_TEST, "sudo -n sh /opt/armsomtest/shell/m2.sh", nullptr, nullptr},
                {"Camera测试", AUTO_TEST, "sudo -n sh /opt/armsomtest/shell/camera.sh", nullptr, nullptr},
                {"FAN测试", FAN_TEST, "sudo -n sh /opt/armsomtest/shell/fan.sh", nullptr, nullptr},
                {"音频测试", AUDIO_TEST, "sudo -n sh /opt/armsomtest/shell/audio.sh", nullptr, nullptr},
                {"40PIN测试", MANUAL_TEST, "", SLOT(on_gpiopass_clicked()), nullptr}
            };
            break;
        case Sige1Board: // armsom-sige1: RK3528, two USB2 ports and two Ethernet ports.
            items = {
                {"USB测试", AUTO_TEST, "sudo sh /opt/armsomtest/shell/usb.sh", nullptr, nullptr},
                {"千兆网口", AUTO_TEST, "sudo sh /opt/armsomtest/shell/eth.sh 1000", nullptr, nullptr},
                {"2.5G网口", AUTO_TEST, "sudo sh /opt/armsomtest/shell/eth.sh 2500", nullptr, nullptr},
                {"WIFI测试", AUTO_TEST, "sudo sh /opt/armsomtest/shell/wifi.sh", nullptr, nullptr},
                {"BT测试", AUTO_TEST, "sudo sh /opt/armsomtest/shell/bt.sh", nullptr, nullptr},
                {"RTC测试", AUTO_TEST, "sudo sh /opt/armsomtest/shell/rtc.sh", nullptr, nullptr},
                {"TFCARD测试", AUTO_TEST, "sudo sh /opt/armsomtest/shell/tfcard.sh", nullptr, nullptr},
                {"音频测试", LISTENING_TEST, "sudo -n sh /opt/armsomtest/shell/audio.sh", nullptr, nullptr},
                {"40PIN测试", MANUAL_TEST, "", SLOT(on_gpiopass_clicked()), nullptr}
            };
            break;
        default: // 默认未知板卡配置
            items = {
                {"USB测试",     AUTO_TEST,   "sudo sh /opt/armsomtest/shell/usb.sh",    nullptr, nullptr},
                {"网口测试",     AUTO_TEST,   "sudo sh /opt/armsomtest/shell/eth.sh",    nullptr, nullptr},
                {"RTC测试",      AUTO_TEST,   "sudo sh /opt/armsomtest/shell/rtc.sh",    nullptr, nullptr}
            };
            break;
    }

    return items;
}

// --- MainWindow 实现 ---
class FactoryCanvasView final : public QGraphicsView
{
public:
    FactoryCanvasView(QWidget *canvas, const QSize &designSize, QWidget *parent)
        : QGraphicsView(parent)
    {
        setObjectName("factoryCanvasView");
        setFrameShape(QFrame::NoFrame);
        setHorizontalScrollBarPolicy(Qt::ScrollBarAlwaysOff);
        setVerticalScrollBarPolicy(Qt::ScrollBarAlwaysOff);
        setBackgroundBrush(canvas->palette().window());
        setRenderHint(QPainter::SmoothPixmapTransform);

        // Keep the original widget coordinates and scale the whole screen together.
        canvas->setFixedSize(designSize);
        auto *canvasScene = new QGraphicsScene(this);
        auto *proxy = canvasScene->addWidget(canvas);
        proxy->setPos(0, 0);
        canvasScene->setSceneRect(proxy->boundingRect());
        setScene(canvasScene);
    }

protected:
    void resizeEvent(QResizeEvent *event) override
    {
        QGraphicsView::resizeEvent(event);
        const QSize area = viewport()->size();
        if (area.isEmpty()) return;
        const qreal factor = qMin(area.width() / sceneRect().width(),
                                  area.height() / sceneRect().height());
        setTransform(QTransform::fromScale(factor, factor));
        centerOn(sceneRect().center());
    }
};

MainWindow::MainWindow(int boardCondition, QWidget *parent)
    : QMainWindow(parent)
    , ui(new Ui::MainWindow)
    , condition(boardCondition)
{
    ui->setupUi(this);
    initUI();
    ui->menubar->hide();
    ui->statusbar->hide();
    const QSize designSize = size();
    setCentralWidget(new FactoryCanvasView(takeCentralWidget(), designSize, this));
}

MainWindow::~MainWindow()
{   
    ui->tableWidget->clearContents();
    delete ui;
}

void MainWindow::initUI()
{
    // 2. 根据 condition 显示对应的板卡图片
    switch (this->condition) {
        case EtaCore3576Board: {
            ui->label_2->setGeometry(75, 112, 500, 394);
            ui->label_2->setScaledContents(false);
            ui->label_2->setAlignment(Qt::AlignCenter);
            ui->label_2->setPixmap(QPixmap(":/images/eta-core3576.png").scaled(
                ui->label_2->size(), Qt::KeepAspectRatio, Qt::SmoothTransformation));
            auto *model = new QLabel("ETA-CORE3576", ui->centralwidget);
            model->setGeometry(74, 66, 500, 42);
            model->setAlignment(Qt::AlignCenter);
            model->setStyleSheet("font-size: 26px; font-weight: bold; color: #193456;");
            auto *guide = new QLabel(ui->centralwidget);
            guide->setGeometry(72, 522, 515, 184);
            guide->setStyleSheet("font-size: 16px; color: #193456;");
            guide->setText(tr("<b>USB</b>　J13 接 U 盘，J14 接键盘或鼠标。<br>"
                              "<b>UART</b>　CN3、CN4、CN5 各自短接 2、3 脚。<br>"
                              "<b>CAN</b>　CN1 接应答器 A，CN2 接应答器 B。<br>"
                              "　　　 两路同时接好，一键测试即可。<br>"
                              "<b>FAN</b>　确认 J2 风扇转动 10 秒后停止。"));
            break;
        }
        case 1:
            ui->label_2->setPixmap(QPixmap(":/images/armsom-cm5-io.png"));
            break;
        case 2:
            ui->label_2->setPixmap(QPixmap(":/images/armsom-sige7.png"));
            break;
        case 3:
            ui->label_2->setPixmap(QPixmap(":/images/armsom-sige7s.png"));
            break;
        case 4:
            ui->label_2->setPixmap(QPixmap(":/images/armsom-sige6.png"));
            break;
        case 5:
            ui->label_2->setPixmap(QPixmap(":/images/armsom-sige7s.png"));
            break;
        case 6:
            ui->label_2->setPixmap(QPixmap(":/images/armsom-cm7s-io.png"));
            break;
        case 7:
            ui->label_2->setScaledContents(false);
            ui->label_2->setPixmap(QPixmap(":/images/armsom-aim7.png").scaled(
                ui->label_2->size(), Qt::KeepAspectRatio, Qt::SmoothTransformation));
            break;
        case Sige5Board:
            ui->label_2->setScaledContents(false);
            ui->label_2->setAlignment(Qt::AlignCenter);
            ui->label_2->setPixmap(QPixmap(":/images/armsom-sige5.jpg").scaled(
                ui->label_2->size(), Qt::KeepAspectRatio, Qt::SmoothTransformation));
            break;
        case Sige1Board:
            ui->label_2->setScaledContents(false);
            ui->label_2->setPixmap(QPixmap(":/images/armsom-sige1.jpg").scaled(
                ui->label_2->size(), Qt::KeepAspectRatio, Qt::SmoothTransformation));
            break;
        default:
            ui->label_2->setPixmap(QPixmap(":/images/armsom-sige7.png"));
            break;
    }

    // 3. 设置表格属性
    const bool eta = condition == EtaCore3576Board;
    const int panelWidth = eta ? 585 : 450;
    ui->tableWidget->setGeometry(650, 67, panelWidth, 560);
    ui->tableWidget->setColumnCount(4);
    ui->tableWidget->horizontalHeader()->setFixedHeight(40);
    ui->tableWidget->horizontalHeader()->setStretchLastSection(true);
    ui->tableWidget->horizontalHeader()->setSectionsClickable(false);

    QStringList header = {"序号", "测试项", "测试类别", "测试状态"};
    ui->tableWidget->setHorizontalHeaderLabels(header);

    QFont font = ui->tableWidget->horizontalHeader()->font();
    font.setBold(true);
    ui->tableWidget->horizontalHeader()->setFont(font);
    ui->tableWidget->horizontalHeader()->setStyleSheet("QHeaderView::section{background:skyblue;}");

    ui->tableWidget->setColumnWidth(0, 60);
    ui->tableWidget->horizontalHeader()->setSectionResizeMode(1, QHeaderView::Stretch);
    ui->tableWidget->horizontalHeader()->setSectionResizeMode(2, QHeaderView::Stretch);
    ui->tableWidget->horizontalHeader()->setSectionResizeMode(3, QHeaderView::Stretch);

    ui->tableWidget->verticalHeader()->setDefaultSectionSize(eta ? 64 : 37);
    ui->tableWidget->verticalHeader()->setVisible(false);
    ui->tableWidget->setEditTriggers(QAbstractItemView::NoEditTriggers);

    // 4. 填充表格内容
    initTestTable(this->condition);

    auto *tabs = new QTabBar(ui->centralwidget);
    tabs->setObjectName("testTabs");
    tabs->setGeometry(650, 30, panelWidth, 30);
    tabs->setExpanding(false);
    const int functionTab = tabs->addTab(tr("功能测试"));
    int agingTab = -1;
    const QRect pageArea(650, 67, panelWidth, 644);
    if (condition != 4) {
        agingTab = tabs->addTab(tr("老化测试"));
        aging = new AgingWidget(ui->centralwidget, eta ? etaShellDir + "aging.sh" : QString());
        aging->setGeometry(pageArea);
        aging->hide();
        connect(aging, &AgingWidget::runningChanged, this, [this](bool running) {
            ui->TestButton->setEnabled(!running && m_runningThreadsCount == 0);
        });
    }

    const int failureTab = tabs->addTab(tr("报错详情"));
    failurePage = new FailurePage(ui->centralwidget);
    failurePage->setGeometry(pageArea);
    failurePage->hide();

    auto *detailsButton = new QPushButton(tr("查看报错"), ui->centralwidget);
    detailsButton->setObjectName("failureDetailsButton");
    if (eta) ui->TestButton->setGeometry(719, 650, 215, 58);
    const QRect runButton = ui->TestButton->geometry();
    detailsButton->setGeometry(runButton.translated(runButton.width() + 16, 0));
    connect(detailsButton, &QPushButton::clicked, tabs, [tabs, failureTab]() {
        tabs->setCurrentIndex(failureTab);
    });
    connect(tabs, &QTabBar::currentChanged, this,
            [this, detailsButton, functionTab, agingTab, failureTab](int index) {
        ui->tableWidget->setVisible(index == functionTab);
        ui->TestButton->setVisible(index == functionTab);
        detailsButton->setVisible(index == functionTab);
        if (aging) aging->setVisible(index == agingTab);
        failurePage->setVisible(index == failureTab);
    });
}

static bool usesManualDecisions(int condition)
{
    return condition == 2 || condition == Sige5Board || condition == EtaCore3576Board;
}

static bool requiresOutputConfirmation(TestType type)
{
    return type == FAN_TEST || type == AUDIO_TEST;
}

void MainWindow::initTestTable(int condition)
{
    QList<TestItem> testList = getTestListByBoard(condition);
    ui->tableWidget->setRowCount(testList.size());

    for (int i = 0; i < testList.size(); ++i) {
        const TestItem &item = testList[i];

        // 第 0 列：序号
        QTableWidgetItem *itemNum = new QTableWidgetItem(QString::number(i + 1));
        itemNum->setTextAlignment(Qt::AlignCenter);
        ui->tableWidget->setItem(i, 0, itemNum);

        // 第 1 列：测试项目名称
        QTableWidgetItem *itemName = new QTableWidgetItem(item.name);
        // UserRole stores the command run by the one-click test.
        const bool listening = item.type == LISTENING_TEST;
        itemName->setData(Qt::UserRole, listening ? QString() : item.scriptPath);
        itemName->setData(Qt::UserRole + 1, static_cast<int>(item.type));
        ui->tableWidget->setItem(i, 1, itemName);

        auto *status = new QTableWidgetItem(tr("等待测试"));
        status->setTextAlignment(Qt::AlignCenter);
        ui->tableWidget->setItem(i, 3, status);

        // 第 2 列
        if (item.type == AUTO_TEST) {
            ui->tableWidget->setItem(i, 2, new QTableWidgetItem("自动测试"));
        } else if (requiresOutputConfirmation(item.type)) {
            auto *controls = new QWidget(ui->tableWidget);
            controls->setObjectName("manualDecision");
            controls->setProperty("row", i);
            controls->setEnabled(false);
            auto *layout = new QHBoxLayout(controls);
            layout->setContentsMargins(0, 0, 0, 0);
            layout->setSpacing(2);
            const QString detail = condition == EtaCore3576Board
                ? tr("[FAIL] J2 / FAN 风扇转动或停止异常，请检查风扇和接线。")
                : item.type == FAN_TEST
                ? tr("[FAIL] 风扇转动或停止异常，请检查风扇和接线。")
                : tr("[FAIL] 人工试听异常，请逐卡检查声音输出。");
            for (bool passed : {true, false}) {
                auto *button = new QPushButton(passed ? tr("通过") : tr("不通过"), controls);
                layout->addWidget(button, 1);
                connect(button, &QPushButton::clicked, this, [this, i, passed, detail]() {
                    if (m_runningThreadsCount || (aging && aging->isRunning())) return;
                    setRowTestResult(i, passed);
                    failurePage->updateResult(ui->tableWidget->item(i, 1)->text(), passed ? QString() : detail);
                });
            }
            ui->tableWidget->setCellWidget(i, 2, controls);
        } else if (item.type == MANUAL_TEST || listening) {
            QPushButton *passBtn = new QPushButton("通过", this);
            // 1. 将当前的行号保存到按钮的 dynamic property 中
            passBtn->setProperty("row", i);

            // 2. 绑定点击事件，通过 Lambda 明确知道点了哪一行
            if (usesManualDecisions(condition)) {
                passBtn->setText(tr("判定"));
                passBtn->setObjectName("manualDecision");
                passBtn->setEnabled(false);
                auto *menu = new QMenu(passBtn);
                for (bool passed : {true, false}) {
                    auto *action = menu->addAction(passed ? tr("通过") : tr("不通过"));
                    connect(action, &QAction::triggered, this, [this, i, passed]() {
                        if (m_runningThreadsCount || (aging && aging->isRunning())) return;
                        setRowTestResult(i, passed);
                        const QString detail = tr("[FAIL] LED 未持续点亮，请核对 J4 针号和治具。");
                        failurePage->updateResult(ui->tableWidget->item(i, 1)->text(), passed ? QString() : detail);
                    });
                }
                passBtn->setMenu(menu);
            } else connect(passBtn, &QPushButton::clicked, this, [this, passBtn]() {
                int row = passBtn->property("row").toInt();
                this->setRowTestResult(row, true); // 触发更新 UI 状态
            });

            const bool gpio = (condition == 1 || condition == 4 || condition == 5 || condition == 6
                               || condition == 7 || condition == Sige1Board || usesManualDecisions(condition))
                              && item.name == QStringLiteral("40PIN测试");
            if (gpio || listening) {
                const QString command = listening ? item.scriptPath
                    : QStringLiteral("sudo -n bash /opt/armsomtest/shell/gpio40.sh --run-gpio");
                auto *controls = new QWidget(ui->tableWidget);
                auto *layout = new QHBoxLayout(controls);
                layout->setContentsMargins(0, 0, 0, 0);
                layout->setSpacing(2);
                auto *startBtn = new QPushButton(QStringLiteral("开始"), controls);
                layout->addWidget(startBtn);
                layout->addWidget(passBtn);
                connect(startBtn, &QPushButton::clicked, this, [this, startBtn, passBtn, command, listening]() {
                    if (m_runningThreadsCount || (aging && aging->isRunning())) return;
                    const int row = passBtn->property("row").toInt();
                    // Each run requires a fresh operator confirmation.
                    for (int col = 0; col < 4; ++col) {
                        if (auto *cell = ui->tableWidget->item(row, col))
                            cell->setBackground(QBrush());
                    }
                    auto *status = ui->tableWidget->item(row, 3);
                    status->setText(listening ? tr("播放中") : tr("测试中"));
                    status->setToolTip(QString());
                    ++m_runningThreadsCount;
                    ui->TestButton->setEnabled(false);
                    if (aging) aging->setEnabled(false);
                    startBtn->setEnabled(false);
                    passBtn->setEnabled(false);
                    auto *thread = new TestThread(-1, command, this);
                    connect(thread, &TestThread::testFinished, this,
                        [this, row, listening, passBtn](int, bool success, const QString &errorOutput) {
                            if (usesManualDecisions(this->condition)) {
                                passBtn->setProperty("ready", success);
                                failurePage->updateResult(ui->tableWidget->item(row, 1)->text(), errorOutput);
                                if (!success) {
                                    setRowTestResult(row, false);
                                    return;
                                }
                            }
                            if (success || listening) {
                                auto *status = ui->tableWidget->item(row, 3);
                                status->setText(success ? tr("等待人工确认") : tr("播放异常，待确认"));
                                status->setToolTip(errorOutput);
                            } else {
                                setRowTestResult(row, false);
                            }
                        });
                    connect(thread, &TestThread::finished, this, [this, thread, startBtn, passBtn]() {
                        --m_runningThreadsCount;
                        ui->TestButton->setEnabled(true);
                        if (aging) aging->setEnabled(true);
                        startBtn->setEnabled(true);
                        passBtn->setEnabled(!usesManualDecisions(this->condition) || passBtn->property("ready").toBool());
                        thread->deleteLater();
                    });
                    thread->start();
                });
                ui->tableWidget->setCellWidget(i, 2, controls);
            } else {
                ui->tableWidget->setCellWidget(i, 2, passBtn);
            }
        }
    }
}

void MainWindow::setRowTestResult(int row, bool isSuccess)
{
    if (row < 0 || row >= ui->tableWidget->rowCount()) return;

    QString resultText = isSuccess ? "通过" : "不通过";
    QColor bgColor = isSuccess ? Qt::green : Qt::red;

    // 1. 更新第 3 列状态文本
    QTableWidgetItem *statusItem = ui->tableWidget->item(row, 3);
    if (!statusItem) {
        statusItem = new QTableWidgetItem();
        ui->tableWidget->setItem(row, 3, statusItem);
    }
    statusItem->setText(resultText);
    statusItem->setTextAlignment(Qt::AlignCenter);

    // 2. 设置整行的背景颜色
    for (int col = 0; col < 4; ++col) {
        QTableWidgetItem *item = ui->tableWidget->item(row, col);
        if (item) {
            item->setBackground(QBrush(bgColor));
        }
    }
}

// 一键测试按钮逻辑
void MainWindow::on_TestButton_clicked()
{
    if (m_runningThreadsCount || (aging && aging->isRunning())) return;
    if (aging) aging->setEnabled(false);
    ui->TestButton->setEnabled(false);
    m_runningThreadsCount = 0;

    int rowCount = ui->tableWidget->rowCount();

    // 1. 扫描：只要脚本路径非空就纳入（AUTO_TEST + 带脚本的 MANUAL_TEST）
    for (int i = 0; i < rowCount; ++i) {
        QTableWidgetItem *nameItem = ui->tableWidget->item(i, 1);
        if (!nameItem) continue;
        QString scriptPath = nameItem->data(Qt::UserRole).toString();
        if (!scriptPath.isEmpty()) {
            m_runningThreadsCount++;
        }
    }

    if (usesManualDecisions(condition)) {
        for (auto *button : ui->tableWidget->findChildren<QWidget *>("manualDecision")) {
            button->setEnabled(false);
            button->setProperty("ready", false);
            const int row = button->property("row").toInt();
            ui->tableWidget->item(row, 3)->setText(tr("等待测试"));
            for (int col = 0; col < 4; ++col) {
                if (auto *cell = ui->tableWidget->item(row, col)) cell->setBackground(QBrush());
            }
        }
    }
    failurePage->startRun(m_runningThreadsCount > 0);
    if (m_runningThreadsCount == 0) {
        ui->TestButton->setEnabled(true);
        if (aging) aging->setEnabled(true);
        return;
    }

    // 2. 逐行启动线程
    for (int i = 0; i < rowCount; ++i) {
        QTableWidgetItem *nameItem = ui->tableWidget->item(i, 1);
        if (!nameItem) continue;

        TestType type = static_cast<TestType>(nameItem->data(Qt::UserRole + 1).toInt());
        QString scriptPath = nameItem->data(Qt::UserRole).toString();

        if (scriptPath.isEmpty()) continue;

        if (condition == EtaCore3576Board) {
            for (int col = 0; col < 4; ++col) {
                if (auto *cell = ui->tableWidget->item(i, col)) cell->setBackground(QBrush());
            }
        }
        // 一键执行的项目回填状态，FAN 和音频成功后仍需人工确认。
        int rowForThread = -1;
        if (type == AUTO_TEST || requiresOutputConfirmation(type)) {
            QTableWidgetItem *statusItem = new QTableWidgetItem(
                condition == EtaCore3576Board && type == FAN_TEST ? tr("试转 10 秒") : tr("测试中..."));
            statusItem->setTextAlignment(Qt::AlignCenter);
            ui->tableWidget->setItem(i, 3, statusItem);
            rowForThread = i;
        }

        TestThread *thread = new TestThread(rowForThread, scriptPath, this);
        connect(thread, &TestThread::testFinished, this, &MainWindow::onTestThreadFinished);

        connect(thread, &TestThread::finished, this, [this, thread]() {
            m_runningThreadsCount--;
            if (m_runningThreadsCount <= 0) {
                bool awaitingConfirmation = false;
                if (usesManualDecisions(condition)) {
                    for (auto *button : ui->tableWidget->findChildren<QWidget *>("manualDecision")) {
                        const bool ready = button->property("ready").toBool();
                        button->setEnabled(ready);
                        awaitingConfirmation |= ready;
                    }
                }
                failurePage->finishRun(awaitingConfirmation);
                ui->TestButton->setEnabled(true);
                if (aging) aging->setEnabled(true);
            }
            thread->deleteLater();
        });

        thread->start();
    }
}

// 接收后台线程测试结果，刷新整行颜色和文本
void MainWindow::onTestThreadFinished(int row, bool isSuccess, const QString &output)
{
    if (row < 0 || row >= ui->tableWidget->rowCount()) return;
    auto *name = ui->tableWidget->item(row, 1);
    const auto type = static_cast<TestType>(name->data(Qt::UserRole + 1).toInt());
    if (isSuccess && requiresOutputConfirmation(type)) {
        auto *decision = ui->tableWidget->cellWidget(row, 2);
        decision->setProperty("ready", true);
        auto *status = ui->tableWidget->item(row, 3);
        status->setText(tr("等待人工确认"));
        status->setToolTip(condition == EtaCore3576Board
            ? tr("确认 J2 风扇转动 10 秒后停止。")
            : type == FAN_TEST
            ? tr("确认风扇实际转动约 10 秒并停止。")
            : tr("确认本轮播放的各声卡都能正常出声。"));
        return;
    }
    setRowTestResult(row, isSuccess);
    if (!isSuccess)
        failurePage->addFailure(name->text(), output);
}

// 单项手动拉起脚本槽函数示例（用于支持调起测试但不在主列表上自动刷颜色的任务）
void MainWindow::on_typec_Button_clicked()
{
    TestThread *typecThread = new TestThread(99, "sudo sh /opt/armsomtest/shell/typec.sh", this);
    connect(typecThread, &TestThread::finished, typecThread, &QObject::deleteLater);
    typecThread->start();
}

void MainWindow::on_usb_Button_clicked()
{
    TestThread *usbThread = new TestThread(99, "sudo sh /opt/armsomtest/shell/usb.sh", this);
    connect(usbThread, &TestThread::finished, usbThread, &QObject::deleteLater);
    usbThread->start();
}

void MainWindow::on_tfcard_Button_clicked()
{
    TestThread *tfcardThread = new TestThread(99, "sudo sh /opt/armsomtest/shell/tfcard.sh", this);
    connect(tfcardThread, &TestThread::finished, tfcardThread, &QObject::deleteLater);
    tfcardThread->start();
}

void MainWindow::on_hdmiin_Button_clicked()
{
    TestThread *hdmiinThread = new TestThread(99, "sudo sh /opt/armsomtest/shell/hdmiin.sh", this);
    connect(hdmiinThread, &TestThread::finished, hdmiinThread, &QObject::deleteLater);
    hdmiinThread->start();
}

void MainWindow::on_Audio_Button_clicked()
{
    TestThread *audioThread = new TestThread(99, "sudo sh /opt/armsomtest/shell/audio.sh", this);
    connect(audioThread, &TestThread::finished, audioThread, &QObject::deleteLater);
    audioThread->start();
}

// 手动测试结果按钮绑定的空槽函数（根据实际需求扩充）
void MainWindow::on_audiopass_clicked() {}
void MainWindow::on_hdmiinpass_clicked() {}
void MainWindow::on_mipipass_clicked() {}
void MainWindow::on_gpiopass_clicked() {}

void MainWindow::closeEvent(QCloseEvent *event)
{
    if ((condition == 7 || condition == Sige1Board || usesManualDecisions(condition)) && m_runningThreadsCount > 0) {
        event->ignore();
        return;
    }
    if (aging && aging->isRunning()) {
        aging->stopTest();
        event->ignore();
        return;
    }
    QMainWindow::closeEvent(event);
}
