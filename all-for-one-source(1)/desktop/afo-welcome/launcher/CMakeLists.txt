# CMakeLists.txt — Build the tiny Qt6 QML launcher for afo-welcome.
#
#   cmake -S launcher -B launcher-build -DCMAKE_BUILD_TYPE=Release
#   cmake --build launcher-build
#
# The image build installs the binary as /usr/lib/afo/afo-welcome and
# Main.qml as /usr/share/afo/afo-welcome/Main.qml (see install rules below).
# Only Debian-maintained Qt6 packages are used (qt6-base-dev,
# qt6-declarative-dev); nothing here forks, patches, or rebuilds a
# Debian package.

cmake_minimum_required(VERSION 3.16)
project(afo-welcome-launcher LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Qml Quick)

add_executable(afo-welcome main.cpp)
target_link_libraries(afo-welcome PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick)

# Installed locations used by afo-welcome.desktop and afo-welcome.sh.
install(TARGETS afo-welcome RUNTIME DESTINATION lib/afo)
install(FILES ../Main.qml DESTINATION share/afo/afo-welcome)
install(FILES ../afo-welcome.desktop DESTINATION share/applications)
install(FILES ../etc/xdg/autostart/afo-welcome.desktop
        DESTINATION etc/xdg/autostart)
