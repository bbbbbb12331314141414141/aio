# tests/test.pro — qmake project for the FileModel CLI harness.
# Build:
#   mkdir -p /tmp/afo-files-test-build && cd /tmp/afo-files-test-build
#   qmake6 ~/workspace/all-for-one/desktop/afo-files/tests/test.pro
#   make
QT += core gui

CONFIG += c++17 console
TARGET = afo-files-test

SOURCES += test_main.cpp \
           ../FileModel.cpp

HEADERS += ../FileModel.h
