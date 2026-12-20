import QtQuick
import "../../../core"

Rectangle {
    id: root

    property var bar: null
    readonly property var mprisService: bar ? bar.mprisService : null
    readonly property bool moduleVisible: !!(mprisService && mprisService.hasPlayer && mprisService.trackTitle.length > 0)

    implicitWidth: Math.min(180, mprisRow.implicitWidth + 16)
    implicitHeight: 24
    width: implicitWidth
    height: implicitHeight
    radius: Theme.radiusPill
    color: Theme.surfaceTonal
    border.width: 1
    border.color: Theme.hairline

    Row {
        id: mprisRow
        anchors.centerIn: parent
        spacing: 5

        Text {
            text: (root.mprisService && root.mprisService.isPlaying) ? "󰏤" : "󰐊"
            color: Theme.inkHi
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(11)
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            text: root.mprisService ? root.mprisService.trackTitle : ""
            color: Theme.ink
            font.family: Theme.fontSans
            font.pixelSize: Theme.px(11)
            elide: Text.ElideRight
            width: Math.min(implicitWidth, 136)
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    TapHandler {
        acceptedButtons: Qt.LeftButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.mprisService) root.mprisService.togglePlaying()
    }

    TapHandler {
        acceptedButtons: Qt.RightButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.mprisService) root.mprisService.next()
    }

    TapHandler {
        acceptedButtons: Qt.MiddleButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.mprisService) root.mprisService.previous()
    }

    WheelHandler {
        onWheel: function(event) {
            if (!root.mprisService || event.angleDelta.y === 0) return;
            if (event.angleDelta.y > 0) root.mprisService.previous();
            else root.mprisService.next();
        }
    }
}
