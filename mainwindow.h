#ifndef MAINWINDOW_H
#define MAINWINDOW_H

#include <QMainWindow>
#include <QTableWidget>
#include <QPushButton>
#include <QHeaderView>

class AgingWidget;
class FailurePage;
class QCloseEvent;

QT_BEGIN_NAMESPACE
namespace Ui { class MainWindow; }
QT_END_NAMESPACE

constexpr int Sige1Board = 8;
constexpr int Sige5Board = 9;
constexpr int EtaCore3576Board = 10;
int getBoardCondition();

enum TestType {
    AUTO_TEST,
    MANUAL_TEST,
    LISTENING_TEST,
    FAN_TEST,
    AUDIO_TEST
};

struct TestItem {
    QString name;
    TestType type;
    QString scriptPath;
    const char* passSlot;
    const char* failSlot;
};

class MainWindow : public QMainWindow
{
    Q_OBJECT

public:
    explicit MainWindow(int boardCondition, QWidget *parent = nullptr);
    ~MainWindow();

protected:
    void closeEvent(QCloseEvent *event) override;

private slots:
    void on_TestButton_clicked();
    
    // 对应接收 TestThread 信号的槽函数
    void onTestThreadFinished(int row, bool isSuccess, const QString &output);

    // 手动测试触发槽
    void on_typec_Button_clicked();
    void on_usb_Button_clicked();
    void on_tfcard_Button_clicked();
    void on_hdmiin_Button_clicked();
    void on_Audio_Button_clicked();

    // 手动判定结果槽
    void on_audiopass_clicked();
    void on_hdmiinpass_clicked();
    void on_mipipass_clicked();
    void on_gpiopass_clicked();

private:
    void initUI();
    void initTestTable(int condition);
    void setRowTestResult(int row, bool isSuccess);

    FailurePage *failurePage = nullptr;
    AgingWidget *aging = nullptr;
    Ui::MainWindow *ui;
    const int condition;
    int m_runningThreadsCount = 0;
};

#endif // MAINWINDOW_H
