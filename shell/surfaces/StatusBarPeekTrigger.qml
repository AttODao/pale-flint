pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"

// Sibling top-edge touch pull-down trigger for Tablet Fullscreen auto-hidden StatusBar.
// Lives outside StatusBar so it stays active when StatusBar.visible === false.
PanelWindow {
    id: root

    property bool isHomeVisible: false
    property bool anyShadeOpen: false
    property bool tabletPeekActive: false

    signal peekRequested()

    visible: Profile.isTabletFullscreen && !root.isHomeVisible && !root.anyShadeOpen && !root.tabletPeekActive

    anchors {
        top: true
        left: true
        right: true
    }

    implicitHeight: 12
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-statusbar-trigger"
    color: "transparent"

    MouseArea {
        anchors.fill: parent
        hoverEnabled: false

        property real pressY: 0
        property bool triggered: false

        onPressed: function(mouse) {
            pressY = mouse.y;
            triggered = false;
        }
        onPositionChanged: function(mouse) {
            if (pressed && !triggered && (mouse.y - pressY) >= 14) {
                triggered = true;
                root.peekRequested();
            }
        }
        onReleased: function(mouse) {
            if (!triggered && (mouse.y - pressY) >= 14) {
                triggered = true;
                root.peekRequested();
            }
        }
        onCanceled: {
            triggered = false;
        }
    }
}
