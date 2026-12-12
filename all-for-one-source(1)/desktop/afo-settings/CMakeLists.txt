cmake_minimum_required(VERSION 3.16)
project(afo-settings VERSION 0.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Qml Quick)

add_executable(afo-settings main.cpp AfoBackend.cpp)
target_link_libraries(afo-settings PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick)
