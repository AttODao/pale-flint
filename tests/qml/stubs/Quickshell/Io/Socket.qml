// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

QtObject {
    property bool connected: false
    property string path: ""
    property var parser: null
    signal connectionStateChanged()
    signal error(int error)
    function write(data) {}
    function flush() {}
}
