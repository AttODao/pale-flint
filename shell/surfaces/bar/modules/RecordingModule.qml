import QtQuick
import "../../../core"
import "../../../components"

// Chamfered recording indicator with dangerOxide square marker and tabular elapsed time.
ChamferSurface {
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

    chamferTL: false
    chamferTR: true
    chamferBL: false
    chamferBR: false
    chamferSize: Theme.chamferSm
    fillColor: Theme.flintPlate
    borderColor: Theme.dangerOxide
    borderWidth: Theme.borderWidth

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

    HoverHandler {
        enabled: !Profile.isTablet
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.bar) root.bar.recorderToggleRequested()
    }
}
