# CallRack - homebrew repository client (compiled aarch64 app).
# Built in the Sailfish SDK (or SDK-docker in CI), NOT via the noarch pipeline.
TARGET = harbour-callrack-wip

CONFIG += sailfishapp sailfishapp_i18n
QT += network

# UI translations (source language English). Device locale picks the .qm;
# SailfishApp::main() installs the translator for harbour-callrack-wip-<lang>.qm.
TRANSLATIONS += \
    translations/harbour-callrack-wip-cs.ts \
    translations/harbour-callrack-wip-de.ts \
    translations/harbour-callrack-wip-pl.ts \
    translations/harbour-callrack-wip-nl.ts \
    translations/harbour-callrack-wip-fr.ts \
    translations/harbour-callrack-wip-it.ts \
    translations/harbour-callrack-wip-es.ts \
    translations/harbour-callrack-wip-fi.ts \
    translations/harbour-callrack-wip-ru.ts \
    translations/harbour-callrack-wip-sv.ts \
    translations/harbour-callrack-wip-da.ts \
    translations/harbour-callrack-wip-nb.ts \
    translations/harbour-callrack-wip-pt.ts \
    translations/harbour-callrack-wip-hu.ts \
    translations/harbour-callrack-wip-uk.ts

SOURCES += \
    src/harbour-callrack-wip.cpp \
    src/installer.cpp

HEADERS += \
    src/installer.h

DISTFILES += \
    qml/harbour-callrack-wip.qml \
    qml/qmldir \
    qml/CatNames.qml \
    qml/Style.qml \
    qml/TintIcon.qml \
    qml/js/callrack.js \
    qml/pages/CategoriesPage.qml \
    qml/pages/AppListPage.qml \
    qml/pages/AppPage.qml \
    qml/pages/AboutPage.qml \
    qml/pages/UpdatesPage.qml \
    qml/pages/FullscreenImage.qml \
    qml/pages/ChangelogPage.qml \
    qml/cover/CoverPage.qml \
    rpm/harbour-callrack-wip.spec \
    harbour-callrack-wip.desktop \
    translations/harbour-callrack-wip-cs.ts \
    translations/harbour-callrack-wip-de.ts \
    translations/harbour-callrack-wip-pl.ts \
    translations/harbour-callrack-wip-nl.ts \
    translations/harbour-callrack-wip-fr.ts \
    translations/harbour-callrack-wip-it.ts \
    translations/harbour-callrack-wip-es.ts \
    translations/harbour-callrack-wip-fi.ts \
    translations/harbour-callrack-wip-ru.ts \
    translations/harbour-callrack-wip-sv.ts \
    translations/harbour-callrack-wip-da.ts \
    translations/harbour-callrack-wip-nb.ts \
    translations/harbour-callrack-wip-pt.ts \
    translations/harbour-callrack-wip-hu.ts \
    translations/harbour-callrack-wip-uk.ts

SAILFISHAPP_ICONS = 86x86 108x108 128x128 172x172
