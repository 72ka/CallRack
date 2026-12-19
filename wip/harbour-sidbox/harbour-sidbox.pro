# SIDbox — live 3-voice SID groove box (reSID + QtMultimedia).
TARGET = harbour-sidbox

CONFIG += sailfishapp c++14
QT += multimedia

INCLUDEPATH += $$PWD

SOURCES += \
    src/harbour-sidbox.cpp \
    src/sidengine.cpp \
    resid/sid.cc \
    resid/envelope.cc \
    resid/extfilt.cc \
    resid/filter.cc \
    resid/pot.cc \
    resid/voice.cc \
    resid/wave.cc

HEADERS += \
    src/sidengine.h

DISTFILES += \
    qml/harbour-sidbox.qml \
    qml/pages/MainPage.qml \
    qml/cover/CoverPage.qml \
    rpm/harbour-sidbox.spec \
    harbour-sidbox.desktop

SAILFISHAPP_ICONS = 86x86 108x108 128x128 172x172
