// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../core"
import "../../../compositor"
import "../../../components"

// Chamfered on-screen keyboard toggle button for desktop and tablet bars.
Item {
    id: root

    property var bar: null
    readonly property bool isTab: Profile.isTablet
    readonly property bool moduleVisible: true
    readonly property int _hitH: bar ? Math.max(Theme.touchTargetMin, Number(bar.barBaseHeight || bar.implicitHeight || 0)) : Theme.touchTargetMin

    implicitWidth: Math.max(Theme.touchTargetMin, isTab ? 44 : 28)
    implicitHeight: _hitH
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: root.visible
    Accessible.role: Accessible.Button
    Accessible.name: "スクリーンキーボード"

    function _triggerOskToggle() {
        if (root.bar && typeof root.bar.oskToggleRequested === "function") {
            root.bar.oskToggleRequested();
        } else {
            CompositorAdapter.oskCommand("toggle");
        }
    }

    Keys.onReturnPressed: function(event) { root._triggerOskToggle(); event.accepted = true; }
    Keys.onEnterPressed: function(event) { root._triggerOskToggle(); event.accepted = true; }
    Keys.onSpacePressed: function(event) { root._triggerOskToggle(); event.accepted = true; }

    ChamferSurface {
        objectName: "oskPlate"
        anchors.centerIn: parent
        width: root.isTab ? 44 : 28
        height: root.isTab ? 34 : 24
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferSm
        fillColor: oskTap.pressed
            ? Theme.surfacePress
            : (root.isTab ? Theme.flintPlate : (oskHover.hovered ? Theme.surfaceHigh : "transparent"))
        borderColor: root.activeFocus
            ? Theme.focusRing
            : ((root.isTab || oskTap.pressed || oskHover.hovered) ? Theme.controlBorder : "transparent")
        borderWidth: root.activeFocus ? 2 : ((root.isTab || oskTap.pressed || oskHover.hovered) ? Theme.borderWidth : 0)

        Text {
            objectName: "oskGlyph"
            anchors.centerIn: parent
            text: "󰌌"
            color: Theme.chalkText
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(root.isTab ? 20 : 13)
        }
    }

    HoverHandler {
        id: oskHover
        enabled: !root.isTab
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        id: oskTap
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root._triggerOskToggle()
    }
}
