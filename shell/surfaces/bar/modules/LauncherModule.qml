// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../core"
import "../../../components"

// Pale Chalk chamfered APPS inlay badge with 4px sparkAmber top-right corner notch.
Item {
    id: root

    property var bar: null
    readonly property bool moduleVisible: true
    readonly property bool isTab: Profile.isTablet
    readonly property int _hitH: bar ? Math.max(Theme.touchTargetMin, Number(bar.barBaseHeight || bar.implicitHeight || 0)) : Theme.touchTargetMin

    implicitWidth: Math.max(Theme.touchTargetMin, launcherBadge.implicitWidth)
    implicitHeight: _hitH
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: root.visible
    Accessible.role: Accessible.Button
    Accessible.name: "アプリランチャー"

    Keys.onReturnPressed: function(event) { if (root.bar) root.bar.launcherRequested(); event.accepted = true; }
    Keys.onEnterPressed: function(event) { if (root.bar) root.bar.launcherRequested(); event.accepted = true; }
    Keys.onSpacePressed: function(event) { if (root.bar) root.bar.launcherRequested(); event.accepted = true; }

    InlayBadge {
        id: launcherBadge
        anchors.centerIn: parent
        height: root.isTab ? 28 : 22
        text: "APPS"
        active: true
        showCornerNotch: true
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferSm
        fontPixelSize: Theme.px(root.isTab ? 11 : 10)
        horizontalPadding: root.isTab ? 10 : 8
        verticalPadding: root.isTab ? 5 : 3
        borderColor: root.activeFocus ? Theme.focusRing : Theme.chalkSurface
        clickable: false
    }

    HoverHandler {
        enabled: !root.isTab
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.bar) root.bar.launcherRequested()
    }
}
