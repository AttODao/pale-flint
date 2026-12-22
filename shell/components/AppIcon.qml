// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"

// Chamfered Architectural Mineral frame housing the original colored Papirus / Android app icon.
// Never applies monochrome or grayscale filters to app artwork.
Item {
    id: root

    property string appId: ""
    property string label: ""
    property url iconSource: ""
    property int iconSize: Profile.isTablet ? 52 : 40
    property int badgeCount: 0
    property bool isAndroid: false
    property bool showFrame: true

    implicitWidth: iconSize
    implicitHeight: iconSize

    readonly property string monogram: {
        var src = label && label.length > 0 ? label : appId;
        if (!src || src.length === 0) return "?";
        var parts = src.split(".");
        var tail = parts[parts.length - 1] || src;
        return tail.charAt(0).toUpperCase();
    }

    ChamferSurface {
        id: frame
        objectName: "appIconFrame"
        anchors.fill: parent
        chamferTL: true
        chamferTR: true
        chamferBL: true
        chamferBR: true
        chamferSize: Theme.chamferMd
        fillColor: root.showFrame ? (img.visible ? Theme.flintWell : Theme.flintPlate) : "transparent"
        borderColor: Theme.hairlineOuter
        borderWidth: root.showFrame ? Theme.borderWidth : 0
        cornerNotch: root.isAndroid
        sparkColor: Theme.sparkAmber

        Image {
            id: img
            objectName: "appIconImage"
            anchors.fill: parent
            anchors.margins: Math.max(2, Math.round(root.iconSize * 0.14))
            source: root.iconSource
            fillMode: Image.PreserveAspectFit
            smooth: true
            visible: status === Image.Ready
        }

        Text {
            visible: !img.visible
            anchors.centerIn: parent
            text: root.monogram
            color: Theme.chalkText
            font.family: Theme.fontMono
            font.pixelSize: Math.round(root.iconSize * 0.42)
            font.weight: Font.DemiBold
        }
    }

    ChamferSurface {
        visible: root.badgeCount > 0
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: -3
        anchors.rightMargin: -3
        width: Math.max(18, badgeText.implicitWidth + 8)
        height: 18
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferSm
        fillColor: Theme.badgeStyle === "accent" ? Theme.accent : Theme.dangerFill
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth

        Text {
            id: badgeText
            anchors.centerIn: parent
            text: root.badgeCount > 99 ? "99+" : String(root.badgeCount)
            color: Theme.badgeStyle === "accent" ? Theme.inkOnChalk : Theme.dangerFg
            font.family: Theme.fontMono
            font.pixelSize: 10
            font.weight: Font.Bold
            font.features: ({ "tnum": 1 })
        }
    }

    Rectangle {
        objectName: "appIconAndroidBadge"
        visible: root.isAndroid
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: -2
        anchors.bottomMargin: -2
        width: 14
        height: 14
        radius: 0
        color: Theme.flintBase
        border.width: Theme.borderWidth
        border.color: Theme.sparkAmber

        Text {
            anchors.centerIn: parent
            text: "A"
            color: Theme.sparkAmber
            font.family: Theme.fontMono
            font.pixelSize: 9
            font.weight: Font.Bold
        }
    }
}
