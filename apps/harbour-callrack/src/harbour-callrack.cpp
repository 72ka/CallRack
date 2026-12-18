#ifdef QT_QML_DEBUG
#include <QtQuick>
#endif

#include <QtQml>
#include <sailfishapp.h>
#include "installer.h"

int main(int argc, char *argv[])
{
    qmlRegisterType<Installer>("harbour.callrack", 1, 0, "Installer");
    return SailfishApp::main(argc, argv);
}
