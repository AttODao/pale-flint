# SPDX-License-Identifier: GPL-3.0-or-later
cmake_minimum_required(VERSION 3.22)
project(pale-flint-apps VERSION 0.0.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Quick QuickControls2 Network)
find_package(Qt6 OPTIONAL_COMPONENTS Test)

qt_standard_project_setup(REQUIRES 6.5)
if(COMMAND qt_policy)
    qt_policy(SET QTP0004 NEW)
endif()

set(PALE_FLINT_DEFAULT_SHELL_DIR "" CACHE STRING "Default installed path to pale-flint/shell QML directory")

qt_add_library(PaleFlintNative STATIC)

qt_add_qml_module(PaleFlintNative
    URI PaleFlint.Native
    VERSION 1.0
    RESOURCE_PREFIX /qt/qml
    OUTPUT_DIRECTORY ${CMAKE_CURRENT_BINARY_DIR}/PaleFlint/Native
    SOURCES
        src/AppHost.h
        src/AppHost.cpp
        src/ConfigFileWatcher.h
        src/ConfigFileWatcher.cpp
        src/DaemonBridge.h
        src/DaemonBridge.cpp
        src/FilesEntryListModel.h
        src/FilesEntryListModel.cpp
        src/ProcessRunner.h
        src/ProcessRunner.cpp
        src/SingleInstanceServer.h
        src/SingleInstanceServer.cpp
        src/SysmonProcessListModel.h
        src/SysmonProcessListModel.cpp
    QML_FILES
        qml/FilesMain.qml
        qml/NativeFilesService.qml
        qml/SysmonMain.qml
        qml/NativeSysmonService.qml
        qml/SettingsMain.qml
        qml/ClockCalendarMain.qml
        qml/NativeClockCalendarService.qml
)

target_include_directories(PaleFlintNative PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_link_libraries(PaleFlintNative
    PUBLIC
        Qt6::Core
        Qt6::Gui
        Qt6::Quick
        Qt6::QuickControls2
        Qt6::Network
)
target_compile_options(PaleFlintNative PRIVATE -Wall -Wextra)

qt_add_executable(pale-flint-apps
    src/main.cpp
)

if(PALE_FLINT_DEFAULT_SHELL_DIR)
    target_compile_definitions(pale-flint-apps PRIVATE
        PALE_FLINT_DEFAULT_SHELL_DIR="${PALE_FLINT_DEFAULT_SHELL_DIR}"
    )
endif()

target_link_libraries(pale-flint-apps
    PRIVATE
        PaleFlintNative
        PaleFlintNativeplugin
        Qt6::Core
        Qt6::Gui
        Qt6::Quick
        Qt6::QuickControls2
        Qt6::Network
)
target_compile_options(pale-flint-apps PRIVATE -Wall -Wextra)

include(GNUInstallDirs)
install(TARGETS pale-flint-apps
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
)

include(CTest)
if(BUILD_TESTING AND Qt6Test_FOUND)
    qt_add_executable(tst_pale_flint_native
        tests/tst_pale_flint_native.cpp
    )
    target_link_libraries(tst_pale_flint_native
        PRIVATE
            PaleFlintNative
            PaleFlintNativeplugin
            Qt6::Core
            Qt6::Gui
            Qt6::Quick
            Qt6::QuickControls2
            Qt6::Test
            Qt6::Network
    )
    target_compile_options(tst_pale_flint_native PRIVATE -Wall -Wextra)
    add_test(NAME tst_pale_flint_native COMMAND tst_pale_flint_native)
    set_tests_properties(tst_pale_flint_native PROPERTIES
        ENVIRONMENT "QT_QPA_PLATFORM=offscreen"
    )
endif()
