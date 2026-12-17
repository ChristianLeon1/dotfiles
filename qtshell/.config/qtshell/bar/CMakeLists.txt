cmake_minimum_required(VERSION 3.21)
project(qtbar LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

find_package(Qt6 6.5 REQUIRED COMPONENTS Core Gui Qml Quick DBus Network)
find_package(LayerShellQt REQUIRED)

add_executable(qtbar
  src/main.cpp
  src/barmanager.cpp src/barmanager.h
  src/hyprland.cpp   src/hyprland.h
  src/sysinfo.cpp    src/sysinfo.h
  src/media.cpp      src/media.h
  src/pomodoro.cpp   src/pomodoro.h
  src/theme.cpp      src/theme.h
  src/gcal.cpp       src/gcal.h
  src/shell.h
)

# Los QML se cargan desde disco: puedes editar estilos sin recompilar.
target_compile_definitions(qtbar PRIVATE QTBAR_QML_DIR="${CMAKE_CURRENT_SOURCE_DIR}/qml")

target_link_libraries(qtbar PRIVATE
  Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus Qt6::Network
  LayerShellQt::Interface
)

install(TARGETS qtbar RUNTIME DESTINATION bin)
