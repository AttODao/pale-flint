import QtQuick

// Minimal stub for qmltestrunner (Quickshell.Io is compiled into quickshell).
QtObject {
    property var command: []
    property bool running: false
    signal exited(int exitCode, int exitStatus)
}
