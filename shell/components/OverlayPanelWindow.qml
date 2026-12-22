// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Wayland

// Shared full-screen Overlay PanelWindow base encapsulating anchors, WlrLayershell
// setup, outside-tap PopupScrim, Escape dismissal, focus scoping, and optional
// fade-out visibility retention so close animations render before unmapping.
PanelWindow {
    id: root

    property bool active: false
    property string panelNamespace: ""
    property bool showScrim: true
    property bool handleEscape: true
    property bool keepVisible: false
    property bool focusWhenActive: true
    property int fadeOutDuration: 0
    property var keysForwardTo: []
    property bool _fadeActive: false

    readonly property bool isVisible: root.active || root._fadeActive || root.keepVisible

    signal dismissRequested()

    default property alias contentData: contentHost.data

    visible: root.isVisible

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusiveZone: -1
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: root.panelNamespace
    color: "transparent"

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

    onActiveChanged: {
        if (active) {
            fadeOutTimer.stop();
            _fadeActive = false;
        } else if (fadeOutDuration > 0) {
            _fadeActive = true;
            fadeOutTimer.interval = fadeOutDuration;
            fadeOutTimer.restart();
        } else {
            fadeOutTimer.stop();
            _fadeActive = false;
        }
    }

    onFadeOutDurationChanged: {
        if (fadeOutDuration <= 0 && _fadeActive) {
            fadeOutTimer.stop();
            _fadeActive = false;
        }
    }

    Timer {
        id: fadeOutTimer
        interval: Math.max(0, root.fadeOutDuration)
        repeat: false
        onTriggered: root._fadeActive = false
    }

    PopupScrim {
        anchors.fill: parent
        active: root.showScrim && root.active
        onDismissed: root.dismissRequested()
    }

    FocusScope {
        id: contentHost
        anchors.fill: parent
        focus: root.focusWhenActive && root.active
        Keys.forwardTo: root.keysForwardTo
        Keys.onEscapePressed: function(event) {
            if (root.handleEscape) {
                root.dismissRequested();
                event.accepted = true;
            }
        }
    }
}
