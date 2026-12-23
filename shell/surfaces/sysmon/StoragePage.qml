pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/Strings.js" as Strings
import "../../core/SysmonAppModel.js" as SysmonAppModel
import "../../components"

// Storage tab: Cleanup jump CTA, root volume category bar + legend, mounted volumes, largest dirs.
Column {
    id: root

    property var service: null
    property string paneMode: "sidebar"

    signal openCleanupRequested()

    spacing: 12

    readonly property var _mounts: root.service ? ListUtil.toArray(root.service.mounts) : []
    readonly property var _cats: (root.service && root.service.storageCategories) ? root.service.storageCategories : ({})
    readonly property var _dirs: root.service ? ListUtil.toArray(root.service.largestDirs) : []
    readonly property real _reclaimBytes: root.service ? (Number(root.service.reclaimableBytes) || 0) : 0

    readonly property var _categoryEntries: {
        const c = root._cats || {};
        const entries = [
            { id: "nixStore", key: "sysmon.storage.cat.nixStore", bytes: Number(c.nixStore) || 0, col: Theme.chalkSurface },
            { id: "droidloom", key: "sysmon.storage.cat.droidloom", bytes: Number(c.droidloom) || 0, col: Theme.sparkAmber },
            { id: "userData", key: "sysmon.storage.cat.userData", bytes: Number(c.userData) || 0, col: Theme.controlBorder },
            { id: "cacheAndLogs", key: "sysmon.storage.cat.cacheAndLogs", bytes: Number(c.cacheAndLogs) || 0, col: Theme.dangerOxide },
            { id: "systemOther", key: "sysmon.storage.cat.systemOther", bytes: Number(c.systemOther) || 0, col: Theme.hairlineOuter },
            { id: "free", key: "sysmon.storage.cat.free", bytes: Number(c.free) || 0, col: Theme.flintWell }
        ];
        return entries;
    }

    readonly property real _categoryTotal: {
        let sum = 0;
        for (let i = 0; i < root._categoryEntries.length; i++) {
            sum += Math.max(0, Number(root._categoryEntries[i].bytes) || 0);
        }
        return Math.max(1, sum);
    }

    readonly property real _maxDirBytes: {
        let m = 1;
        for (let i = 0; i < root._dirs.length; i++) {
            const b = Number(root._dirs[i] && root._dirs[i].bytes) || 0;
            if (b > m) m = b;
        }
        return m;
    }

    // 1. Action Bar: 1-tap Jump to Cleanup + Rescan
    Flow {
        id: actionFlow
        width: parent.width
        spacing: 8

        InlayBadge {
            objectName: "sysmonStorageOpenCleanupBtn"
            maxWidth: Math.max(80, actionFlow.width)
            text: Strings.t("sysmon.overview.openCleanup", Config.locale)
                + (root._reclaimBytes > 0 ? (" (" + SysmonAppModel.formatBytes(root._reclaimBytes) + ")") : "")
            uppercase: false
            active: true
            showCornerNotch: true
            clickable: true
            fontPixelSize: Theme.px(11)
            horizontalPadding: 10
            verticalPadding: Profile.isTablet ? 10 : 5
            activeFillColor: Theme.sparkAmber
            activeTextColor: Theme.inkOnChalk
            borderColor: Theme.sparkAmber
            onClicked: root.openCleanupRequested()
        }

        InlayBadge {
            objectName: "sysmonStorageRescanBtn"
            maxWidth: Math.max(80, actionFlow.width)
            text: Strings.t("sysmon.refresh", Config.locale)
            uppercase: false
            active: false
            clickable: !(root.service && root.service.storageScanning)
            enabled: !(root.service && root.service.storageScanning)
            fontPixelSize: Theme.px(11)
            horizontalPadding: 10
            verticalPadding: Profile.isTablet ? 10 : 5
            onClicked: {
                if (root.service && typeof root.service.scanStorage === "function") {
                    root.service.scanStorage();
                }
            }
        }
    }

    // 2. Category Breakdown Stacked Bar + Legend
    ChamferSurface {
        width: parent.width
        implicitHeight: catCol.implicitHeight + 20
        height: implicitHeight
        clip: true
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintPlate
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true

        Column {
            id: catCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 8

            Text {
                width: parent.width
                text: Strings.t("sysmon.storage.categories", Config.locale).toUpperCase()
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
                elide: Text.ElideRight
            }

            RecessedWell {
                width: parent.width
                height: 14
                clip: true

                Row {
                    anchors.fill: parent
                    anchors.margins: 1
                    spacing: 1

                    Repeater {
                        model: root._categoryEntries

                        delegate: Rectangle {
                            required property var modelData
                            readonly property real ratio: Math.max(0, (Number(modelData.bytes) || 0) / root._categoryTotal)
                            visible: ratio > 0.005
                            width: Math.max(2, Math.floor((catCol.width - 8) * ratio))
                            height: parent.height
                            radius: 0
                            color: modelData.col
                        }
                    }
                }
            }

            Grid {
                width: parent.width
                columns: root.width >= 520 ? 3 : 2
                columnSpacing: 8
                rowSpacing: 6

                Repeater {
                    model: root._categoryEntries

                    delegate: Row {
                        id: legRow
                        required property var modelData
                        width: Math.max(70, Math.floor((catCol.width - (root.width >= 520 ? 16 : 8)) / (root.width >= 520 ? 3 : 2)))
                        spacing: 6

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 8
                            height: 8
                            radius: 0
                            color: legRow.modelData.col
                            border.width: 1
                            border.color: Theme.hairlineOuter
                        }

                        Column {
                            width: Math.max(40, parent.width - 14)
                            spacing: 1

                            Text {
                                width: parent.width
                                text: Strings.t(legRow.modelData.key, Config.locale)
                                color: Theme.flintTextMuted
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(10)
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: SysmonAppModel.formatBytes(legRow.modelData.bytes)
                                color: Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(11)
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }
    }

    // 3. Mounted Volumes
    ChamferSurface {
        width: parent.width
        implicitHeight: mntCol.implicitHeight + 20
        height: implicitHeight
        clip: true
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintPlate
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true

        Column {
            id: mntCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 8

            Text {
                width: parent.width
                text: Strings.t("sysmon.storage.mounts", Config.locale).toUpperCase()
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
                elide: Text.ElideRight
            }

            Repeater {
                model: root._mounts

                delegate: Column {
                    id: mntRow
                    required property var modelData
                    readonly property int pct: Math.max(0, Math.min(100, Math.round(Number(mntRow.modelData.percent) || 0)))
                    width: mntCol.width
                    spacing: 4

                    Row {
                        width: parent.width
                        spacing: 6

                        Text {
                            width: Math.max(50, parent.width - 130)
                            text: String(mntRow.modelData.mountpoint || "/")
                                + (mntRow.modelData.fstype ? ("  (" + String(mntRow.modelData.fstype) + ")") : "")
                            color: Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(11)
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Text {
                            width: 124
                            horizontalAlignment: Text.AlignRight
                            text: SysmonAppModel.formatCompactBytes(Number(mntRow.modelData.usedBytes) || 0)
                                + " / " + SysmonAppModel.formatCompactBytes(Number(mntRow.modelData.totalBytes) || 0)
                                + " (" + mntRow.pct + "%)"
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(10)
                            font.features: ({ "tnum": 1 })
                            elide: Text.ElideRight
                        }
                    }

                    SegmentedMeter {
                        width: parent.width
                        height: 6
                        segments: 12
                        gap: 2
                        value: mntRow.pct / 100.0
                        low: mntRow.pct >= 90
                        fillColor: mntRow.pct >= 75 ? Theme.sparkAmber : Theme.chalkSurface
                        lowColor: Theme.dangerOxide
                    }
                }
            }
        }
    }

    // 4. Largest Directories
    ChamferSurface {
        width: parent.width
        implicitHeight: dirCol.implicitHeight + 20
        height: implicitHeight
        clip: true
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintPlate
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true

        Column {
            id: dirCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 8

            Text {
                width: parent.width
                text: Strings.t("sysmon.storage.largestDirs", Config.locale).toUpperCase()
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
                elide: Text.ElideRight
            }

            Repeater {
                model: root._dirs.slice(0, 12)

                delegate: Column {
                    id: dirRow
                    required property var modelData
                    readonly property real dirBytes: Number(dirRow.modelData.bytes) || 0
                    readonly property real ratio: Math.min(1, dirBytes / root._maxDirBytes)
                    width: dirCol.width
                    spacing: 3

                    Row {
                        width: parent.width
                        spacing: 6

                        Text {
                            width: Math.max(50, parent.width - 84)
                            text: String(dirRow.modelData.path || "—")
                            color: Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(11)
                            elide: Text.ElideMiddle
                        }

                        Text {
                            width: 78
                            horizontalAlignment: Text.AlignRight
                            text: SysmonAppModel.formatBytes(dirRow.dirBytes)
                            color: Theme.sparkAmber
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(11)
                            font.features: ({ "tnum": 1 })
                        }
                    }

                    RecessedWell {
                        width: parent.width
                        height: 6
                        clip: true

                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.margins: 1
                            width: Math.max(2, Math.round((parent.width - 2) * dirRow.ratio))
                            radius: 0
                            color: Theme.sparkAmber
                        }
                    }
                }
            }
        }
    }
}
