# afo-files.pro — qmake project for the AFO Files launcher binary.
# Build (out of source, keeps this directory clean):
#   mkdir -p /tmp/afo-files-build && cd /tmp/afo-files-build
#   qmake6 ~/workspace/all-for-one/desktop/afo-files/afo-files.pro
#   make
#   cp afo-files-bin ~/workspace/all-for-one/desktop/afo-files/
QT += qml quick gui

CONFIG += c++17
TARGET = afo-files-bin

SOURCES += main.cpp \
           FileModel.cpp

HEADERS += FileModel.h
