// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../core"
import "../../../components"

// Full bar-height hit wrapper around a compact 28x28 visual clipboard button.
Item {
    id: root

    property var bar: null
    readonly property bool moduleVisible: true
    readonly property int _hitH: bar ? Math.max(Theme.touchTargetMin, Number(bar.barBaseHeight || bar.implicitHeight || 0)) : Theme.touchTargetMin

    implicitWidth: Math.max(Theme.touchTargetMin, 28)
    implicitHeight: _hitH
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: root.visible
    Accessible.role: Accessible.Button
    Accessible.name: "クリップボード"

    Keys.onReturnPressed: function(event) { if (root.bar) root.bar.clipboardRequested(); event.accepted = true; }
    Keys.onEnterPressed: function(event) { if (root.bar) root.bar.clipboardRequested(); event.accepted = true; }
    Keys.onSpacePressed: function(event) { if (root.bar) root.bar.clipboardRequested(); event.accepted = true; }

    ChamferSurface {
        anchors.centerIn: parent
        width: 28
        height: 28
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferSm
        fillColor: clipTap.pressed
            ? Theme.surfacePress
            : ((!Profile.isTablet && clipHover.hovered) ? Theme.surfaceHigh : "transparent")
        borderColor: root.activeFocus
            ? Theme.focusRing
            : ((!Profile.isTablet && clipHover.hovered) ? Theme.controlBorder : "transparent")
        borderWidth: root.activeFocus ? 2 : ((!Profile.isTablet && clipHover.hovered) ? Theme.borderWidth : 0)

        Text {
            anchors.centerIn: parent
            text: "󰅌"
            color: Theme.chalkText
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(12)
        }
    }

    HoverHandler {
        id: clipHover
        enabled: !Profile.isTablet
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        id: clipTap
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.bar) root.bar.clipboardRequested()
    }
}
