import QtQuick
import "../../../core"

Rectangle {
    id: root

    property var bar: null
    readonly property int jobsCount: bar ? bar.attosJobsCount : 0
    readonly property bool preparing: !!(bar && bar.attosJobsPreparingForShutdown)
    readonly property bool moduleVisible: jobsCount > 0 || preparing

    implicitWidth: jobsRow.implicitWidth + 14
    implicitHeight: 22
    width: implicitWidth
    height: implicitHeight
    radius: Theme.radiusPill
    color: preparing ? Theme.danger : Theme.accent

    Row {
        id: jobsRow
        anchors.centerIn: parent
        spacing: 4

        Text {
            text: "󰑓"
            color: Theme.accentFg
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(11)
        }

        Text {
            text: String(root.jobsCount)
            color: Theme.accentFg
            font.family: Theme.fontSans
            font.pixelSize: Theme.px(11)
            font.weight: Font.DemiBold
        }
    }

    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.bar) root.bar.attosJobsRequested()
    }
}
