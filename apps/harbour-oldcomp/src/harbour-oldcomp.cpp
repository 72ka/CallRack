// Entry point for building via the Sailfish SDK (the compiled-binary variant).
// Note: the app can also be deployed without building - as pure QML via `sailfish-qml`
// (see .desktop Exec). This file is for packaging it into an RPM in the SDK.
#ifdef QT_QML_DEBUG
#include <QtQuick>
#endif

#include <sailfishapp.h>

int main(int argc, char *argv[])
{
    return SailfishApp::main(argc, argv);
}
