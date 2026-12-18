// Vstupní bod pro build přes Sailfish SDK (varianta s kompilovanou binárkou).
// Pozn.: appka jde nasadit i bez buildu — jako čisté QML přes `sailfish-qml`
// (viz .desktop Exec). Tenhle soubor je pro případ, že ji chceš zabalit do RPM v SDK.
#ifdef QT_QML_DEBUG
#include <QtQuick>
#endif

#include <sailfishapp.h>

int main(int argc, char *argv[])
{
    return SailfishApp::main(argc, argv);
}
