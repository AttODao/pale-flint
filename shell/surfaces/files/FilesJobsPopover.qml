pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/Strings.js" as Strings
import "../../core/FilesAppModel.js" as FilesAppModel
import "../../components"

// TRANSFERS & SYNC Mineral v2 popover showing live OpenCloud sync, network transfers, and archive jobs.
Item {
    id: root

    property var service: null
    property var ui: FilesAppModel.uiMetrics(false)

    signal closeRequested()

    readonly property var _activeJobs: root.service ? ListUtil.toArray(root.service.activeJobs) : []
    readonly property var _recentJobs: root.service ? ListUtil.toArray(root.service.recentJobs) : []
    readonly property int _cardW: Math.min(400, Math.max(260, root.width - 20))
    readonly property int _cardH: Math.min(440, Math.max(200, root.height - 20))

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45)
        ForgivingTapHandler { onActivated: root.closeRequested() }
    }

    ChamferSurface {
        id: card
        objectName: "filesJobsPopoverCard"
        width: root._cardW
        height: root._cardH
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.top: parent.top
        anchors.topMargin: 10
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintBase
        borderColor: Theme.hairlineOuter
        insetHairline: true
        cornerNotch: true
        sparkColor: Theme.sparkAmber
        clip: true

        TapHandler { /* swallow backdrop tap */ }

        // Header
        Item {
            id: hdr
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: root.ui.navRowH + 8

            Text {
                anchors.left: parent.left
                anchors.leftMargin: root.ui.cardPad
                anchors.right: clearBtn.visible ? clearBtn.left : closeBtn.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                text: Strings.t("files.jobs.title", Config.locale)
                color: Theme.sparkAmber
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.captionPx)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.9
                elide: Text.ElideRight
            }

            InlayBadge {
                id: clearBtn
                visible: root._recentJobs.length > 0
                anchors.right: closeBtn.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                text: Strings.t("files.jobs.clearDone", Config.locale)
                uppercase: false
                fontPixelSize: Theme.px(root.ui.captionPx)
                clickable: true
                onClicked: if (root.service) root.service.clearRecentJobs()
            }

            InlayBadge {
                id: closeBtn
                anchors.right: parent.right
                anchors.rightMargin: root.ui.cardPad
                anchors.verticalCenter: parent.verticalCenter
                text: "×"
                fontPixelSize: Theme.px(root.ui.bodyPx)
                clickable: true
                onClicked: root.closeRequested()
            }

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Theme.hairlineInner
            }
        }

        Flickable {
            id: jobsFlick
            anchors.top: hdr.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            contentWidth: width
            contentHeight: jobsCol.implicitHeight + root.ui.cardPad * 2
            clip: true
            boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds

            Column {
                id: jobsCol
                x: root.ui.cardPad
                y: root.ui.cardPad
                width: Math.max(0, jobsFlick.width - root.ui.cardPad * 2)
                spacing: 8

                Text {
                    visible: root._activeJobs.length === 0 && root._recentJobs.length === 0
                    width: parent.width
                    topPadding: 20
                    horizontalAlignment: Text.AlignHCenter
                    text: Strings.t("files.jobs.empty", Config.locale)
                    color: Theme.flintTextMuted
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(root.ui.bodyPx)
                    elide: Text.ElideRight
                }

                Repeater {
                    model: root._activeJobs

                    delegate: ChamferSurface {
                        id: activeJobCard
                        required property var modelData
                        readonly property string jobId: String((modelData && modelData.id) || "")
                        readonly property int pct: Math.max(0, Math.min(100, Math.round(Number(modelData && modelData.percent) || 0)))

                        width: jobsCol.width
                        height: activeJobCol.implicitHeight + 16
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: Theme.flintPlate
                        borderColor: Theme.sparkDim

                        Column {
                            id: activeJobCol
                            x: 8
                            y: 8
                            width: Math.max(0, parent.width - 16)
                            spacing: 5

                            Row {
                                width: parent.width
                                spacing: 6

                                Text {
                                    width: Math.max(0, parent.width - cancelBtn.implicitWidth - 6)
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: String((activeJobCard.modelData && activeJobCard.modelData.title) || "Transfer")
                                    color: Theme.chalkText
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(root.ui.bodyPx)
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                InlayBadge {
                                    id: cancelBtn
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "×"
                                    fontPixelSize: Theme.px(root.ui.captionPx)
                                    inactiveTextColor: Theme.dangerOxide
                                    borderColor: Theme.dangerFill
                                    clickable: true
                                    onClicked: if (root.service) root.service.cancelJob(activeJobCard.jobId)
                                }
                            }

                            SegmentedMeter {
                                width: parent.width
                                height: 6
                                segments: 12
                                value: activeJobCard.pct / 100.0
                                fillColor: Theme.sparkAmber
                                emptyColor: Theme.hairlineOuter
                            }

                            Row {
                                width: parent.width
                                spacing: 6

                                Text {
                                    width: Math.max(0, parent.width - 44)
                                    text: String((activeJobCard.modelData && activeJobCard.modelData.detail) || "")
                                    color: Theme.flintTextMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(root.ui.monoSmallPx)
                                    elide: Text.ElideMiddle
                                }

                                Text {
                                    width: 38
                                    horizontalAlignment: Text.AlignRight
                                    text: activeJobCard.pct + "%"
                                    color: Theme.sparkAmber
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(root.ui.monoSmallPx)
                                    font.features: ({ "tnum": 1 })
                                }
                            }
                        }
                    }
                }

                Repeater {
                    model: root._recentJobs

                    delegate: ChamferSurface {
                        id: recentJobCard
                        required property var modelData
                        readonly property bool isErr: String((modelData && modelData.status) || "") === "error"

                        width: jobsCol.width
                        height: root.ui.navRowH + 8
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: Theme.flintWell
                        borderColor: Theme.hairlineInner

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            Text {
                                width: Math.max(0, parent.width - statusBadge.implicitWidth - 6)
                                anchors.verticalCenter: parent.verticalCenter
                                text: String((recentJobCard.modelData && recentJobCard.modelData.title) || "Job")
                                color: Theme.chalkText
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(root.ui.bodyPx)
                                elide: Text.ElideRight
                            }

                            InlayBadge {
                                id: statusBadge
                                anchors.verticalCenter: parent.verticalCenter
                                text: recentJobCard.isErr ? "ERR" : "OK"
                                fontPixelSize: Theme.px(root.ui.captionPx)
                                inactiveTextColor: recentJobCard.isErr ? Theme.dangerOxide : "#9EC4A6"
                                borderColor: recentJobCard.isErr ? Theme.dangerFill : "#2E4635"
                            }
                        }
                    }
                }
            }
        }
    }
}
