import QtQuick

// Minimal stub for qmltestrunner (Quickshell.Io is compiled into quickshell).
QtObject {
    property var command: []
    property bool running: false
    property bool stdinEnabled: false
    property QtObject stdout: null
    property QtObject stderr: null
    signal exited(int exitCode, int exitStatus)
    function write(data) {}
}
