// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../core"
import "../../../components"

// Chamfered AttosJobs counter badge (chalkSurface when active, dangerFill when preparing for shutdown).
// Root Item spans full bar height and minimum touch target width (WCAG 2.5.8 / 44px tablet).
Item {
    id: root

    property var bar: null
    readonly property bool attosJobsEnabled: !!(Config.integrations && Config.integrations.attosJobs && Config.integrations.attosJobs.enabled === true)
    readonly property int jobsCount: bar ? bar.attosJobsCount : 0
    readonly property bool preparing: !!(bar && bar.attosJobsPreparingForShutdown)
    readonly property bool moduleVisible: attosJobsEnabled && (jobsCount > 0 || preparing)
    readonly property int _hitH: bar ? Math.max(Theme.touchTargetMin, Number(bar.barBaseHeight || bar.implicitHeight || 0)) : Theme.touchTargetMin

    implicitWidth: Math.max(Theme.touchTargetMin, jobsRow.implicitWidth + 14)
    implicitHeight: _hitH
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: root.visible && root.moduleVisible
    Accessible.role: Accessible.Button
    Accessible.name: root.preparing ? ("シャットダウン保留ジョブ " + root.jobsCount + " 件") : ("実行中ジョブ " + root.jobsCount + " 件")

    Keys.onReturnPressed: function(event) { if (root.bar) root.bar.attosJobsRequested(); event.accepted = true; }
    Keys.onEnterPressed: function(event) { if (root.bar) root.bar.attosJobsRequested(); event.accepted = true; }
    Keys.onSpacePressed: function(event) { if (root.bar) root.bar.attosJobsRequested(); event.accepted = true; }

    ChamferSurface {
        anchors.centerIn: parent
        width: jobsRow.implicitWidth + 14
        height: 22
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferSm
        fillColor: root.preparing ? Theme.dangerFill : Theme.chalkSurface
        borderColor: root.activeFocus ? Theme.focusRing : (root.preparing ? Theme.dangerFill : Theme.chalkSurface)
        borderWidth: root.activeFocus ? 2 : Theme.borderWidth
        cornerNotch: !root.preparing
        sparkColor: Theme.sparkAmber

        Row {
            id: jobsRow
            anchors.centerIn: parent
            spacing: 4

            Text {
                text: "󰑓"
                color: root.preparing ? Theme.dangerFg : Theme.inkOnChalk
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(11)
            }

            Text {
                text: String(root.jobsCount)
                color: root.preparing ? Theme.dangerFg : Theme.inkOnChalk
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                font.weight: Font.Bold
                font.features: ({ "tnum": 1 })
            }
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
