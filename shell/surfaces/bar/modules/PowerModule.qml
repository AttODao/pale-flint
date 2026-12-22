// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../core"
import "../../../components"

// Chamfered CTRL button turning Pale Chalk inlay when Control Center is open.
// Right-click opens Session Menu so bar keeps direct session access.
Item {
    id: root

    property var bar: null
    readonly property bool active: !!(bar && bar.controlCenterOpen)
    readonly property bool moduleVisible: true
    readonly property int _hitH: bar ? Math.max(Theme.touchTargetMin, Number(bar.barBaseHeight || bar.implicitHeight || 0)) : Theme.touchTargetMin

    implicitWidth: Math.max(Theme.touchTargetMin, ctrlBadge.implicitWidth)
    implicitHeight: _hitH
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: root.visible
    Accessible.role: Accessible.Button
    Accessible.name: "コントロールセンター"

    Keys.onReturnPressed: function(event) { if (root.bar) root.bar.controlCenterRequested(); event.accepted = true; }
    Keys.onEnterPressed: function(event) { if (root.bar) root.bar.controlCenterRequested(); event.accepted = true; }
    Keys.onSpacePressed: function(event) { if (root.bar) root.bar.controlCenterRequested(); event.accepted = true; }

    InlayBadge {
        id: ctrlBadge
        anchors.centerIn: parent
        height: 22
        text: "CTRL"
        active: root.active
        showCornerNotch: root.active
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferSm
        fontPixelSize: Theme.px(10)
        horizontalPadding: 8
        verticalPadding: 3
        borderColor: root.activeFocus ? Theme.focusRing : (root.active ? Theme.chalkSurface : Theme.controlBorder)
        clickable: false
    }

    HoverHandler {
        enabled: !Profile.isTablet
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        acceptedButtons: Qt.LeftButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.bar) root.bar.controlCenterRequested()
    }

    TapHandler {
        acceptedButtons: Qt.RightButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.bar) root.bar.sessionMenuRequested()
    }
}
