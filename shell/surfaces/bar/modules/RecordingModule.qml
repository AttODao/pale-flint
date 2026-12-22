// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../core"
import "../../../components"

// Chamfered recording indicator with dangerOxide square marker and tabular elapsed time.
Item {
    id: root

    property var bar: null
    readonly property bool recorderEnabled: !!(Config.integrations
        && Config.integrations.recorder
        && Config.integrations.recorder.enabled === true)
    readonly property bool moduleVisible: !!(bar && bar.recordingActive && recorderEnabled)
    readonly property string elapsedText: bar ? String(bar.recordingElapsedText || "") : ""
    readonly property int _hitH: bar ? Math.max(Theme.touchTargetMin, Number(bar.barBaseHeight || bar.implicitHeight || 0)) : Theme.touchTargetMin

    implicitWidth: Math.max(Theme.touchTargetMin, recRow.implicitWidth + 14)
    implicitHeight: _hitH
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: root.visible && root.moduleVisible
    Accessible.role: Accessible.Button
    Accessible.name: root.elapsedText.length > 0 ? ("画面録画中 " + root.elapsedText) : "画面録画中"

    Keys.onReturnPressed: function(event) { if (root.bar) root.bar.recorderToggleRequested(); event.accepted = true; }
    Keys.onEnterPressed: function(event) { if (root.bar) root.bar.recorderToggleRequested(); event.accepted = true; }
    Keys.onSpacePressed: function(event) { if (root.bar) root.bar.recorderToggleRequested(); event.accepted = true; }

    ChamferSurface {
        anchors.centerIn: parent
        width: Math.max(22, recRow.implicitWidth + 14)
        height: 22
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferSm
        fillColor: Theme.flintPlate
        borderColor: root.activeFocus ? Theme.focusRing : Theme.dangerOxide
        borderWidth: root.activeFocus ? 2 : Theme.borderWidth

        Row {
            id: recRow
            anchors.centerIn: parent
            spacing: 5

            Rectangle {
                width: 6
                height: 6
                radius: 0
                color: Theme.dangerOxide
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                visible: root.elapsedText.length > 0
                text: root.elapsedText
                color: Theme.dangerOxide
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    HoverHandler {
        enabled: !Profile.isTablet
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.bar) root.bar.recorderToggleRequested()
    }
}
