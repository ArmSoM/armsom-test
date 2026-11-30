#ifndef FAILUREPAGE_H
#define FAILUREPAGE_H

#include <QWidget>

class QLabel;
class QTreeWidget;

class FailurePage : public QWidget
{
public:
    explicit FailurePage(QWidget *parent = nullptr);
    void startRun(bool hasTests);
    void addFailure(const QString &testName, const QString &output);
    void finishRun();

private:
    QLabel *summary;
    QTreeWidget *failures;
};

#endif
