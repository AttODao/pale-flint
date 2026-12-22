// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../core"
import "../../../components"

// Chamfered brightness readout with tabular monospace percentage.
Item {
    id: root

    property var bar: null
    readonly property var brightnessService: bar ? bar.brightnessService : null
    readonly property bool moduleVisible: !!(brightnessService && brightnessService.available)
    readonly property real level: brightnessService ? brightnessService.brightness : 0.7
    readonly property string iconGlyph: level < 0.34 ? "󰃞" : (level < 0.67 ? "󰃟" : "󰃠")
    readonly property int _hitH: bar ? Math.max(Theme.touchTargetMin, Number(bar.barBaseHeight || bar.implicitHeight || 0)) : Theme.touchTargetMin

    implicitWidth: Math.max(Theme.touchTargetMin, brightRow.implicitWidth + 14)
    implicitHeight: _hitH
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: root.visible && root.moduleVisible
    Accessible.role: Accessible.Button
    Accessible.name: "明るさ " + Math.round(root.level * 100) + "%"

    Keys.onReturnPressed: function(event) { if (root.bar) root.bar.controlCenterRequested(); event.accepted = true; }
    Keys.onEnterPressed: function(event) { if (root.bar) root.bar.controlCenterRequested(); event.accepted = true; }
    Keys.onSpacePressed: function(event) { if (root.bar) root.bar.controlCenterRequested(); event.accepted = true; }

    ChamferSurface {
        anchors.centerIn: parent
        width: Math.max(24, brightRow.implicitWidth + 14)
        height: 24
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferSm
        fillColor: brightTap.pressed
            ? Theme.surfacePress
            : (brightHover.hovered ? Theme.flintPlate : "transparent")
        borderColor: root.activeFocus ? Theme.focusRing : (brightHover.hovered ? Theme.controlBorder : "transparent")
        borderWidth: root.activeFocus ? 2 : (brightHover.hovered ? Theme.borderWidth : 0)

        Row {
            id: brightRow
            anchors.centerIn: parent
            spacing: 4

            Text {
                text: root.iconGlyph
                color: Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(12)
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                text: Math.round(root.level * 100) + "%"
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                font.features: ({ "tnum": 1 })
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    HoverHandler {
        id: brightHover
        enabled: !Profile.isTablet
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        id: brightTap
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.bar) root.bar.controlCenterRequested()
    }

    WheelHandler {
        onWheel: function(event) {
            if (root.brightnessService && event.angleDelta.y !== 0) {
                root.brightnessService.stepBrightness(event.angleDelta.y > 0 ? 0.05 : -0.05);
            }
        }
    }
}
