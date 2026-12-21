import QtQuick
import "../../../core"
import "../../../components"

// Chamfered AttosJobs counter badge (chalkSurface when active, dangerOxide when preparing for shutdown).
ChamferSurface {
    id: root

    property var bar: null
    readonly property int jobsCount: bar ? bar.attosJobsCount : 0
    readonly property bool preparing: !!(bar && bar.attosJobsPreparingForShutdown)
    readonly property bool moduleVisible: jobsCount > 0 || preparing

    implicitWidth: jobsRow.implicitWidth + 14
    implicitHeight: 22
    width: implicitWidth
    height: implicitHeight

    chamferTL: false
    chamferTR: true
    chamferBL: false
    chamferBR: false
    chamferSize: Theme.chamferSm
    fillColor: preparing ? Theme.dangerOxide : Theme.chalkSurface
    borderColor: preparing ? Theme.dangerOxide : Theme.chalkSurface
    borderWidth: Theme.borderWidth
    cornerNotch: !preparing
    sparkColor: Theme.sparkAmber

    Row {
        id: jobsRow
        anchors.centerIn: parent
        spacing: 4

        Text {
            text: "󰑓"
            color: root.preparing ? Theme.chalkText : Theme.inkOnChalk
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(11)
        }

        Text {
            text: String(root.jobsCount)
            color: root.preparing ? Theme.chalkText : Theme.inkOnChalk
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(10)
            font.weight: Font.Bold
            font.features: ({ "tnum": 1 })
        }
    }

    HoverHandler {
        enabled: !Profile.isTablet
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.bar) root.bar.attosJobsRequested()
    }
}
