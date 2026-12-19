#ifdef QT_QML_DEBUG
#include <QtQuick>
#endif

#include <QtQml>
#include <sailfishapp.h>
#include "sidengine.h"

int main(int argc, char *argv[])
{
    qmlRegisterType<SidEngine>("harbour.sidbox", 1, 0, "SidEngine");
    return SailfishApp::main(argc, argv);
}
