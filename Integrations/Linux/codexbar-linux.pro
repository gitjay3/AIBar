QT += core gui widgets quick qml quickcontrols2 network svg
unix: QT += dbus
CONFIG += c++17
# Windows: a GUI-subsystem app, so login autostart does not open a console window.
!win32: CONFIG += console
CONFIG -= app_bundle
TARGET = codexbar-linux
# Windows desktop app is branded as AIBar (alongside the bundled aibar-cli.exe CLI).
win32: TARGET = AIBar
win32: RC_ICONS = icon.ico
win32: LIBS += -ldwmapi -luser32 -lshell32 -ladvapi32
SOURCES += main.cpp DesktopController.cpp
HEADERS += DesktopController.h
# Toast notifications through C++/WinRT (Windows SDK); WindowsApp.lib provides the WinRT activation entry points.
win32 {
    SOURCES += WindowsToast.cpp
    HEADERS += WindowsToast.h
    LIBS += -lwindowsapp -lole32
}
RESOURCES += desktop.qrc provider_icons brand_icons
# UI translations: lupdate scans the QML/JS, lrelease embeds the .qm files under :/i18n.
TRANSLATIONS = i18n/qml_ko.ts
CONFIG += lrelease embed_translations
lupdate_only { SOURCES += qml/*.qml Shared/Usage.js Shared/Notifications.js }
provider_icons.files = $$files($$PWD/../../Sources/CodexBar/Resources/ProviderIcon-*.svg)
provider_icons.prefix = /logos
provider_icons.base = $$PWD/../../Sources/CodexBar/Resources
# Curated full-color logos (the macOS app's brand icon style); providers without one use the tinted template.
brand_icons.files = $$files($$PWD/../../Sources/CodexBar/Resources/Brand-ProviderIcon-*)
brand_icons.prefix = /brand
brand_icons.base = $$PWD/../../Sources/CodexBar/Resources
!win32-msvc: QMAKE_CXXFLAGS += -Wall -Wextra
unix {
    target.path = $$PREFIX/bin
    isEmpty(PREFIX): target.path = /usr/local/bin
    INSTALLS += target
}

DESKTOP_VERSION = $$(CODEXBAR_DESKTOP_VERSION)
isEmpty(DESKTOP_VERSION): DESKTOP_VERSION = 0.1.0
DEFINES += CODEXBAR_DESKTOP_VERSION=\\\"$$DESKTOP_VERSION\\\"
