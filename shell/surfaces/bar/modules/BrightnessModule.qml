import QtQuick
import "../../../core"

Rectangle {
    id: root

    property var bar: null
    readonly property var brightnessService: bar ? bar.brightnessService : null
    readonly property bool moduleVisible: !!(brightnessService && brightnessService.available)
    readonly property real level: brightnessService ? brightnessService.brightness : 0.7
    readonly property string iconGlyph: level < 0.34 ? "󰃞" : (level < 0.67 ? "󰃟" : "󰃠")

    implicitWidth: brightRow.implicitWidth + 14
    implicitHeight: 24
    width: implicitWidth
    height: implicitHeight
    radius: Theme.radiusPill
    color: brightTap.pressed
        ? Theme.surfacePress
        : (brightHover.hovered ? Theme.surfaceTonal : "transparent")

    Row {
        id: brightRow
        anchors.centerIn: parent
        spacing: 4

        Text {
            text: root.iconGlyph
            color: Theme.ink
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(13)
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            text: Math.round(root.level * 100) + "%"
            color: Theme.inkMuted
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(11)
            anchors.verticalCenter: parent.verticalCenter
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
