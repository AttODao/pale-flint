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
    property real chamferSize: 6
    property int minHeightPx: (Profile.isTablet || Profile.isTabletDevice) ? 44 : 32
    property int fontSizePx: Theme.px(compact ? 11 : 12)
    property bool mono: false

    signal clicked()

    readonly property real _padX: compact ? 14 : 20
    readonly property real _glyphW: glyphName.length > 0 ? (compact ? 13 : 15) : 0
    readonly property real _gap: (glyphName.length > 0 && text.length > 0) ? 6 : 0

    implicitHeight: Math.max((Profile.isTablet || Profile.isTabletDevice) ? 44 : 0, Math.max(minHeightPx, compact ? 28 : 34))
    implicitWidth: Math.max(
        glyphName.length > 0 && text.length === 0 ? implicitHeight : 44,
        _glyphW + _gap + (text.length > 0 ? btnLabel.implicitWidth : 0) + _padX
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
        spacing: root._gap

        MineralGlyph {
            visible: root.glyphName.length > 0
            name: root.glyphName
            glyphSize: root.compact ? 13 : 15
            strokeColor: root._fg
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            id: btnLabel
            visible: root.text.length > 0
            width: Math.min(implicitWidth, Math.max(0, root.width - root._padX - root._glyphW - root._gap))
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

    HoverHandler {
        enabled: !Profile.isTablet
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    }

    ForgivingTapHandler {
        id: mouse
        enabled: root.enabled
        onActivated: root.clicked()
    }
}
