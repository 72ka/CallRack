# CallRack - homebrew repository client (compiled aarch64 app).
# Built in the Sailfish SDK (or SDK-docker in CI), NOT via the noarch pipeline.
TARGET = harbour-callrack

CONFIG += sailfishapp sailfishapp_i18n
QT += network

# UI translations (source language English). Device locale picks the .qm;
# SailfishApp::main() installs the translator for harbour-callrack-<lang>.qm.
TRANSLATIONS += \
    translations/harbour-callrack-cs.ts \
    translations/harbour-callrack-de.ts \
    translations/harbour-callrack-pl.ts \
    translations/harbour-callrack-nl.ts \
    translations/harbour-callrack-fr.ts \
    translations/harbour-callrack-it.ts \
    translations/harbour-callrack-es.ts \
    translations/harbour-callrack-fi.ts \
    translations/harbour-callrack-ru.ts \
    translations/harbour-callrack-sv.ts \
    translations/harbour-callrack-da.ts \
    translations/harbour-callrack-nb.ts \
    translations/harbour-callrack-pt.ts \
    translations/harbour-callrack-hu.ts \
    translations/harbour-callrack-uk.ts

SOURCES += \
    src/harbour-callrack.cpp \
    src/installer.cpp

HEADERS += \
    src/installer.h

DISTFILES += \
    qml/harbour-callrack.qml \
    qml/qmldir \
    qml/CatNames.qml \
    qml/Style.qml \
    qml/TintIcon.qml \
    qml/js/callrack.js \
    qml/pages/CategoriesPage.qml \
    qml/pages/AppListPage.qml \
    qml/pages/AppPage.qml \
    qml/pages/AboutPage.qml \
    qml/pages/SettingsPage.qml \
    qml/pages/UpdatesPage.qml \
    qml/pages/FullscreenImage.qml \
    qml/pages/ChangelogPage.qml \
    qml/cover/CoverPage.qml \
    rpm/harbour-callrack.spec \
    harbour-callrack.desktop \
    translations/harbour-callrack-cs.ts \
    translations/harbour-callrack-de.ts \
    translations/harbour-callrack-pl.ts \
    translations/harbour-callrack-nl.ts \
    translations/harbour-callrack-fr.ts \
    translations/harbour-callrack-it.ts \
    translations/harbour-callrack-es.ts \
    translations/harbour-callrack-fi.ts \
    translations/harbour-callrack-ru.ts \
    translations/harbour-callrack-sv.ts \
    translations/harbour-callrack-da.ts \
    translations/harbour-callrack-nb.ts \
    translations/harbour-callrack-pt.ts \
    translations/harbour-callrack-hu.ts \
    translations/harbour-callrack-uk.ts

SAILFISHAPP_ICONS = 86x86 108x108 128x128 172x172
