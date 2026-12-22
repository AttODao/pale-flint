// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../core"
import "../../../components"

// Privacy capture indicator with distinct glyphs (screen/camera/mic) instead of bare amber dot.
Item {
    id: root

    property var bar: null
    readonly property bool isTab: Profile.isTablet
    readonly property bool screenActive: !!(bar && bar.privacyState && bar.privacyState.screenActive)
    readonly property bool micActive: !!(bar && bar.privacyState && bar.privacyState.micActive)
    readonly property bool cameraActive: !!(bar && bar.privacyState && bar.privacyState.cameraActive)
    readonly property bool moduleVisible: !!(bar && bar.showPrivacyDot)
    readonly property int _hitH: bar ? Math.max(Theme.touchTargetMin, Number(bar.barBaseHeight || bar.implicitHeight || 0)) : Theme.touchTargetMin

    implicitWidth: Math.max(Theme.touchTargetMin, pill.width)
    implicitHeight: _hitH
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: root.visible && root.moduleVisible
    Accessible.role: Accessible.Button
    Accessible.name: {
        const parts = [];
        if (root.screenActive) parts.push("画面録画中");
        if (root.cameraActive) parts.push("カメラ使用中");
        if (root.micActive || parts.length === 0) parts.push("マイク使用中");
        return parts.join("・");
    }

    Keys.onReturnPressed: function(event) { if (root.bar) root.bar.privacyPopoverOpen = !root.bar.privacyPopoverOpen; event.accepted = true; }
    Keys.onEnterPressed: function(event) { if (root.bar) root.bar.privacyPopoverOpen = !root.bar.privacyPopoverOpen; event.accepted = true; }
    Keys.onSpacePressed: function(event) { if (root.bar) root.bar.privacyPopoverOpen = !root.bar.privacyPopoverOpen; event.accepted = true; }

    ChamferSurface {
        id: pill
        objectName: "privacyPill"
        anchors.centerIn: parent
        width: Math.max(root.isTab ? 38 : 22, privRow.implicitWidth + (root.isTab ? 14 : 8))
        height: root.isTab ? 34 : 22
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferSm
        fillColor: root.screenActive
            ? Theme.dangerBg
            : (root.isTab ? Theme.flintPlate : "transparent")
        borderColor: root.activeFocus
            ? Theme.focusRing
            : (root.screenActive ? Theme.dangerOxide : (root.isTab ? Theme.sparkAmber : "transparent"))
        borderWidth: root.activeFocus ? 2 : ((root.isTab || root.screenActive) ? Theme.borderWidth : 0)

        Row {
            id: privRow
            anchors.centerIn: parent
            spacing: root.isTab ? 6 : 3

            Text {
                objectName: "privacyScreenGlyph"
                visible: root.screenActive
                anchors.verticalCenter: parent.verticalCenter
                text: "󰍹"
                color: Theme.dangerOxide
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.isTab ? 17 : 11)
            }

            Text {
                objectName: "privacyCameraGlyph"
                visible: root.cameraActive
                anchors.verticalCenter: parent.verticalCenter
                text: "󰄀"
                color: Theme.sparkAmber
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.isTab ? 17 : 11)
            }

            Text {
                objectName: "privacyMicGlyph"
                visible: root.micActive || (!root.screenActive && !root.cameraActive)
                anchors.verticalCenter: parent.verticalCenter
                text: "󰍬"
                color: Theme.sparkAmber
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.isTab ? 17 : 11)
            }
        }
    }

    HoverHandler {
        enabled: !root.isTab
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: {
            if (root.bar) {
                root.bar.privacyPopoverOpen = !root.bar.privacyPopoverOpen;
            }
        }
    }
}
