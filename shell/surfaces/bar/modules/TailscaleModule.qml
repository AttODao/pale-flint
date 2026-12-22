// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../core"

// Distinct VPN/mesh Tailscale glyph indicator when connected (PF-12).
Item {
    id: root

    property var bar: null
    readonly property bool moduleVisible: !!(bar && bar.tailscaleConnected)
    readonly property int _hitH: bar ? Math.max(Theme.touchTargetMin, Number(bar.barBaseHeight || bar.implicitHeight || 0)) : Theme.touchTargetMin

    implicitWidth: Math.max(Theme.touchTargetMin, 24)
    implicitHeight: _hitH
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: root.visible && root.moduleVisible
    Accessible.role: Accessible.Button
    Accessible.name: "Tailscale 接続中"

    Keys.onReturnPressed: function(event) { if (root.bar) root.bar.tailscaleRequested(); event.accepted = true; }
    Keys.onEnterPressed: function(event) { if (root.bar) root.bar.tailscaleRequested(); event.accepted = true; }
    Keys.onSpacePressed: function(event) { if (root.bar) root.bar.tailscaleRequested(); event.accepted = true; }

    Rectangle {
        anchors.centerIn: parent
        width: 22
        height: 22
        radius: 0
        color: "transparent"
        border.width: root.activeFocus ? 2 : 0
        border.color: Theme.focusRing

        Text {
            anchors.centerIn: parent
            text: "󰖂"
            color: Theme.sparkAmber
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(12)
        }
    }

    HoverHandler {
        enabled: !Profile.isTablet
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.bar) root.bar.tailscaleRequested()
    }
}
