#include "failurepage.h"

#include <QLabel>
#include <QTreeWidget>
#include <QVBoxLayout>

FailurePage::FailurePage(QWidget *parent)
    : QWidget(parent), summary(new QLabel(tr("请先运行一键测试。"), this)),
      failures(new QTreeWidget(this))
{
    auto *layout = new QVBoxLayout(this);
    layout->setContentsMargins(0, 0, 0, 0);
    summary->setObjectName("failureSummary");
    summary->setWordWrap(true);
    failures->setObjectName("failureList");
    failures->setHeaderHidden(true);
    failures->setWordWrap(true);
    failures->setTextElideMode(Qt::ElideNone);
    failures->setVerticalScrollMode(QAbstractItemView::ScrollPerPixel);
    layout->addWidget(summary);
    layout->addWidget(failures);
}

void FailurePage::startRun(bool hasTests)
{
    failures->clear();
    summary->setText(hasTests ? tr("测试进行中，等待结果…") : tr("本轮没有可执行的一键测试项目。"));
}

void FailurePage::addFailure(const QString &testName, const QString &output)
{
    auto *test = new QTreeWidgetItem(failures, {testName});
    QFont font = test->font(0);
    font.setBold(true);
    test->setFont(0, font);

    const auto lines = output.split('\n', Qt::SkipEmptyParts);
    for (const QString &line : lines) {
        const QString text = line.trimmed();
        if (text.startsWith("[FAIL]", Qt::CaseInsensitive) && !text.mid(6).trimmed().isEmpty())
            new QTreeWidgetItem(test, {text.mid(6).trimmed()});
    }

    // Keep the underlying command errors and exit status available for diagnosis.
    auto *log = test;
    if (test->childCount() > 0)
        log = new QTreeWidgetItem(test, {tr("原始输出")});
    for (const QString &line : lines)
        new QTreeWidgetItem(log, {line});

    test->setExpanded(true);
    summary->setText(tr("测试进行中，已有 %1 项未通过。").arg(failures->topLevelItemCount()));
}

void FailurePage::finishRun(bool awaitingConfirmation)
{
    const int count = failures->topLevelItemCount();
    QString text = count ? tr("本轮一键测试有 %1 项未通过。").arg(count)
                         : tr("本轮自动检查通过。");
    if (awaitingConfirmation)
        text += tr("请完成待确认项目的人工判定。");
    summary->setText(text);
}

void FailurePage::updateResult(const QString &testName, const QString &error)
{
    for (auto *item : failures->findItems(testName, Qt::MatchExactly))
        delete item;
    if (!error.isEmpty()) addFailure(testName, error);
    summary->setText(tr("当前记录 %1 项未通过，人工判定状态见功能测试页。")
                     .arg(failures->topLevelItemCount()));
}
