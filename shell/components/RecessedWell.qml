// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"

// Sunken mineral tray for workspace slots, slider channels, telemetry boxes, and dock wells.
// Uses flintWell fill with a 1px dark top/left edge and faint bottom/right catchlight.
Item {
    id: root

    property bool chamferTL: false
    property bool chamferTR: false
    property bool chamferBL: false
    property bool chamferBR: false
    property real chamferSize: 0

    property color fillColor: Theme.flintWell
    property color topBorderColor: Theme.wellBorder
    property color bottomBorderColor: Theme.wellCatchlight
    property real borderWidth: Theme.borderWidth

    readonly property bool _useChamfer: chamferSize > 0 && (chamferTL || chamferTR || chamferBL || chamferBR)

    Rectangle {
        anchors.fill: parent
        z: -1
        visible: !root._useChamfer
        color: root.fillColor

        // Top & left recessed inner shadow
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: root.borderWidth
            color: root.topBorderColor
        }
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            width: root.borderWidth
            color: root.topBorderColor
        }

        // Bottom & right faint catchlight
        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: root.borderWidth
            color: root.bottomBorderColor
        }
        Rectangle {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            width: root.borderWidth
            color: root.bottomBorderColor
        }
    }

    ChamferSurface {
        anchors.fill: parent
        z: -1
        visible: root._useChamfer
        chamferTL: root.chamferTL
        chamferTR: root.chamferTR
        chamferBL: root.chamferBL
        chamferBR: root.chamferBR
        chamferSize: root.chamferSize
        fillColor: root.fillColor
        borderColor: root.topBorderColor
        borderWidth: root.borderWidth
        insetHairline: false
    }

    // Bottom catchlight accent line inside chamfered wells.
    Rectangle {
        visible: root._useChamfer && root.height > 2
        z: -1
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottomMargin: root.borderWidth
        anchors.leftMargin: root.chamferBL ? root.chamferSize : root.borderWidth
        anchors.rightMargin: root.chamferBR ? root.chamferSize : root.borderWidth
        height: 1
        color: root.bottomBorderColor
    }
}
