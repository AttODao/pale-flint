import QtQuick
import "../../../core"
import "../../../components"

// Chamfered brightness readout with tabular monospace percentage.
ChamferSurface {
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

    chamferTL: false
    chamferTR: true
    chamferBL: false
    chamferBR: false
    chamferSize: Theme.chamferSm
    fillColor: brightTap.pressed
        ? Theme.surfacePress
        : (brightHover.hovered ? Theme.flintPlate : "transparent")
    borderColor: brightHover.hovered ? Theme.hairlineOuter : "transparent"
    borderWidth: brightHover.hovered ? Theme.borderWidth : 0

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
