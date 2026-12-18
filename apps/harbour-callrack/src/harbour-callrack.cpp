#ifdef QT_QML_DEBUG
#include <QtQuick>
#endif

#include <QtQml>
#include <sailfishapp.h>
#include "packagekit.h"

int main(int argc, char *argv[])
{
    qmlRegisterType<PackageKit>("harbour.callrack", 1, 0, "PackageKit");
    return SailfishApp::main(argc, argv);
}
