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

    Item {
        id: triggerArea
        anchors.fill: parent

        property bool triggered: false

        function _maybeTrigger() {
            if (peekDrag.active && !triggerArea.triggered && peekDrag.activeTranslation.y >= 12) {
                triggerArea.triggered = true;
                root.peekRequested();
            }
        }

        DragHandler {
            id: peekDrag
            target: null
            xAxis.enabled: false
            yAxis.enabled: true
            dragThreshold: 4

            onActiveChanged: {
                if (active) {
                    triggerArea.triggered = false;
                    triggerArea._maybeTrigger();
                } else {
                    triggerArea.triggered = false;
                }
            }

            onActiveTranslationChanged: triggerArea._maybeTrigger()

            onCanceled: {
                triggerArea.triggered = false;
            }
        }
    }
}
