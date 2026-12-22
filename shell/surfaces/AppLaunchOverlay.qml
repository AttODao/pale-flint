pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"

// Non-blocking matte Architectural Mineral launch splash shown while a newly launched app is starting up.
// Tap the plate to dismiss immediately; auto-dismisses on CompositorAdapter.toplevelOpened
// or after an 8000ms safety timeout.
PanelWindow {
    id: root

    readonly property bool active: content.active

    visible: active

    anchors {
        top: true
    }
    margins.top: Profile.isTablet ? 64 : 56
    implicitWidth: 280
    implicitHeight: 74
    exclusiveZone: -1
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-app-launch"
    color: "transparent"

    function showLaunch(appInfo) {
        content.showLaunch(appInfo);
    }

    function dismiss() {
        content.dismiss();
    }

    function handleToplevelOpened(toplevel) {
        content.handleToplevelOpened(toplevel);
    }

    AppLaunchOverlayContent {
        id: content
        anchors.fill: parent
    }
}
