# CallRack - homebrew repository client (compiled aarch64 app).
# Built in the Sailfish SDK (or SDK-docker in CI), NOT via the noarch pipeline.
TARGET = harbour-callrack

CONFIG += sailfishapp
QT += dbus network

SOURCES += \
    src/harbour-callrack.cpp \
    src/packagekit.cpp

HEADERS += \
    src/packagekit.h

DISTFILES += \
    qml/harbour-callrack.qml \
    qml/js/callrack.js \
    qml/pages/CategoriesPage.qml \
    qml/pages/AppListPage.qml \
    qml/pages/AppPage.qml \
    qml/cover/CoverPage.qml \
    rpm/harbour-callrack.spec \
    harbour-callrack.desktop

SAILFISHAPP_ICONS = 86x86 108x108 128x128 172x172
