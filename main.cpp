#include "mainwindow.h"

#include <QApplication>

int main(int argc, char *argv[])
{
    const int boardCondition = getBoardCondition();
    if (boardCondition == Sige1Board) {
        // X11 shared-memory updates leave Qt windows black on Sige1.
        qputenv("QT_XCB_NO_MITSHM", "1");
    }

    QApplication a(argc, argv);
    MainWindow w(boardCondition);
    w.show();
    w.setWindowTitle(boardCondition == EtaCore3576Board
                     ? "ArmSoM 产测软件  ·  ETA-CORE3576" : "ArmSoM产测软件v1.0.3");
    return a.exec();
}
