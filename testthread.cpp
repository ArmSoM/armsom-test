#include "testthread.h"

TestThread::TestThread(int itemNum, const QString &command, QObject *parent)
    : QThread(parent)
    , m_itemNum(itemNum)
    , m_command(command)
{
}

TestThread::~TestThread()
{
}

void TestThread::run()
{
    if (m_itemNum == 99) {
        qDebug() << "[Manual Thread] Executing:" << m_command;
        if (!m_command.isEmpty()) {
            QProcess::execute(m_command);
        }
        return;
    }

    if (m_command.isEmpty()) {
        emit testFinished(m_itemNum, false, tr("未配置测试命令。"));
        return;
    }

    qDebug() << "[Auto Thread Start] Row:" << m_itemNum << "Cmd:" << m_command;

    QProcess process;
    process.setProcessChannelMode(QProcess::MergedChannels);
    process.start("bash", QStringList() << "-c" << m_command);
    const bool finished = process.waitForFinished(-1);

    int exitCode = process.exitCode();
    QProcess::ExitStatus exitStatus = process.exitStatus();

    const bool isSuccess = finished && exitStatus == QProcess::NormalExit && exitCode == 0;

    qDebug() << "[Auto Thread Done] Row:" << m_itemNum 
             << "ExitCode:" << exitCode 
             << "Result:" << (isSuccess ? "PASS" : "FAIL");

    QString output;
    if (!isSuccess) {
        output = QString::fromLocal8Bit(process.readAllStandardOutput()).trimmed();
        if (!output.isEmpty()) output += QLatin1Char('\n');
        if (!finished)
            output += tr("测试命令未能完成：%1").arg(process.errorString());
        else if (exitStatus == QProcess::CrashExit)
            output += tr("测试进程异常终止。");
        else
            output += tr("退出码：%1").arg(exitCode);
    }
    emit testFinished(m_itemNum, isSuccess, output);
}