// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// Minimal test-only base replacing OverlayPanelWindow (Quickshell.Wayland WlrLayershell).
Item {
    id: root
    width: 480
    height: 800

    property bool active: false
    property string panelNamespace: ""
    property bool showScrim: true
    property bool handleEscape: true
    property bool keepVisible: false
    property bool focusWhenActive: true
    property int fadeOutDuration: 0
    property var keysForwardTo: []

    readonly property bool isVisible: root.active || root.keepVisible

    signal dismissRequested()

    function open() {
        active = true;
    }

    function close() {
        active = false;
    }

    function toggle() {
        if (active) close();
        else open();
    }
}
