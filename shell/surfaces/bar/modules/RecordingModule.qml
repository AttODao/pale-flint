import QtQuick
import "../../../core"

Rectangle {
    id: root

    property var bar: null
    readonly property bool recorderEnabled: !Config.integrations
        || !Config.integrations.recorder
        || Config.integrations.recorder.enabled !== false
    readonly property bool moduleVisible: !!(bar && bar.recordingActive && recorderEnabled)
    readonly property string elapsedText: bar ? String(bar.recordingElapsedText || "") : ""

    implicitWidth: recRow.implicitWidth + 14
    implicitHeight: 22
    width: implicitWidth
    height: implicitHeight
    radius: Theme.radiusPill
    color: Theme.dangerBg

    Row {
        id: recRow
        anchors.centerIn: parent
        spacing: 5

        Rectangle {
            width: 8
            height: 8
            radius: 4
            color: Theme.danger
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            visible: root.elapsedText.length > 0
            text: root.elapsedText
            color: Theme.danger
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(11)
            font.weight: Font.DemiBold
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.bar) root.bar.recorderToggleRequested()
    }
}
