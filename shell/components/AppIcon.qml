import QtQuick
import "../core"

// Squircle app icon with restrained monochrome/tonal fallback + optional badge.
Item {
    id: root

    property string appId: ""
    property string label: ""
    property url iconSource: ""
    property int iconSize: Profile.isTablet ? 52 : 40
    property int badgeCount: 0
    property bool isAndroid: false

    implicitWidth: iconSize
    implicitHeight: iconSize

    readonly property string monogram: {
        var src = label && label.length > 0 ? label : appId;
        if (!src || src.length === 0) return "?";
        var parts = src.split(".");
        var tail = parts[parts.length - 1] || src;
        return tail.charAt(0).toUpperCase();
    }

    Rectangle {
        id: squircle
        anchors.fill: parent
        radius: Math.round(root.iconSize * 0.24)
        color: Theme.surfaceTonal
        gradient: img.visible ? null : fallbackGradient
        border.width: 1
        border.color: Theme.hairline
        clip: true

        Gradient {
            id: fallbackGradient
            GradientStop { position: 0.0; color: Theme.surfaceHigh }
            GradientStop { position: 1.0; color: Theme.surfaceTonal }
        }

        Image {
            id: img
            anchors.fill: parent
            anchors.margins: Math.round(root.iconSize * 0.14)
            source: root.iconSource
            fillMode: Image.PreserveAspectFit
            smooth: true
            visible: status === Image.Ready
        }

        Text {
            visible: !img.visible
            anchors.centerIn: parent
            text: root.monogram
            color: Theme.inkHi
            font.family: Theme.fontSans
            font.pixelSize: Math.round(root.iconSize * 0.42)
            font.weight: Font.Medium
        }
    }

    Rectangle {
        visible: root.badgeCount > 0
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: -3
        anchors.rightMargin: -3
        width: Math.max(18, badgeText.implicitWidth + 8)
        height: 18
        radius: 9
        color: Theme.badgeStyle === "accent" ? Theme.accent : Theme.danger
        border.width: 1
        border.color: Theme.hairlineTop

        Text {
            id: badgeText
            anchors.centerIn: parent
            text: root.badgeCount > 99 ? "99+" : String(root.badgeCount)
            color: Theme.accentFg
            font.family: Theme.fontSans
            font.pixelSize: 10
            font.weight: Font.Bold
        }
    }

    Rectangle {
        visible: root.isAndroid
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: -2
        anchors.bottomMargin: -2
        width: 14
        height: 14
        radius: 7
        color: Theme.surfaceHigh
        border.width: 1
        border.color: Theme.hairline

        Text {
            anchors.centerIn: parent
            text: "A"
            color: Theme.ok
            font.family: Theme.fontMono
            font.pixelSize: 9
            font.weight: Font.Bold
        }
    }
}
