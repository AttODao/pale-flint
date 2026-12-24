pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../core"
import "../../components"

// Architectural Mineral v2 rectilinear/chamfered button (zero pill radii, zero blur).
Item {
    id: root

    property string text: ""
    property string glyphName: ""
    property color fillColor: Theme.flintPlate
    property color activeFillColor: Theme.chalkSurface
    property color borderColor: Theme.hairlineOuter
    property color textColor: Theme.chalkText
    property color activeTextColor: Theme.inkOnChalk
    property bool active: false
    property bool compact: false
    property bool primary: false
    property bool danger: false
    property bool enabled: true
    property real chamferSize: 6
    property int minHeightPx: (Profile.isTablet || Profile.isTabletDevice) ? 44 : 32
    property int fontSizePx: Theme.px(compact ? 11 : 12)
    property bool mono: false

    signal clicked()

    implicitHeight: Math.max(minHeightPx, compact ? 28 : 34)
    implicitWidth: Math.max(
        glyphName.length > 0 && text.length === 0 ? implicitHeight : 44,
        contentRow.implicitWidth + (compact ? 14 : 20)
    )
    opacity: enabled ? (mouse.pressed ? 0.85 : 1.0) : 0.45

    readonly property color _bg: {
        if (root.primary) return Theme.sparkAmber;
        if (root.danger) return Theme.dangerFill;
        if (root.active) return root.activeFillColor;
        if (mouse.pressed) return Theme.hairlineOuter;
        return root.fillColor;
    }
    readonly property color _fg: {
        if (root.primary) return Theme.inkOnChalk;
        if (root.danger) return Theme.chalkText;
        if (root.active) return root.activeTextColor;
        return root.textColor;
    }
    readonly property color _border: {
        if (root.primary) return Theme.sparkAmber;
        if (root.danger) return Theme.dangerOxide;
        if (root.active) return root.activeFillColor;
        return root.borderColor;
    }

    ChamferSurface {
        anchors.fill: parent
        chamferTL: false
        chamferBL: false
        chamferBR: false
        chamferTR: true
        chamferSize: root.chamferSize
        fillColor: root._bg
        borderColor: root._border
        borderWidth: 1
    }

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: (root.glyphName.length > 0 && root.text.length > 0) ? 6 : 0

        MineralGlyph {
            visible: root.glyphName.length > 0
            name: root.glyphName
            glyphSize: root.compact ? 13 : 15
            strokeColor: root._fg
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            visible: root.text.length > 0
            text: root.text
            color: root._fg
            font.family: root.mono ? Theme.fontMono : Theme.fontSans
            font.pixelSize: root.fontSizePx
            font.weight: (root.active || root.primary) ? Font.DemiBold : Font.Medium
            font.features: root.mono ? ({ "tnum": 1 }) : ({})
            elide: Text.ElideRight
            maximumLineCount: 1
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: root.enabled
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }
}
