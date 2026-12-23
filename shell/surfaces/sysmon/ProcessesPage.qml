pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/Strings.js" as Strings
import "../../core/SysmonAppModel.js" as SysmonAppModel
import "../../components"

// Processes tab: Process-tab-ONLY search bar, category filter, sort chips,
// selected process inspector (SIGTERM + 2-step SIGKILL), and responsive process list.
Column {
    id: root

    property var service: null
    property string paneMode: "sidebar"
    property string searchQuery: ""
    property string kindFilter: "all" // "all" | "app" | "droidloom" | "system"
    property string sortBy: "cpu"     // "cpu" | "mem" | "name"
    property int selectedPid: -1
    property bool _confirmSigkill: false

    spacing: 10

    function focusSearch() {
        searchInput.forceActiveFocus();
        searchInput.selectAll();
    }

    function clearSearch() {
        searchInput.text = "";
        root.searchQuery = "";
    }

    function selectPid(pid) {
        root.selectedPid = Number(pid) || -1;
        root._confirmSigkill = false;
        sigkillResetTimer.stop();
    }

    onSelectedPidChanged: {
        root._confirmSigkill = false;
        sigkillResetTimer.stop();
    }

    Timer {
        id: sigkillResetTimer
        interval: 4000
        repeat: false
        onTriggered: root._confirmSigkill = false
    }

    readonly property var _filteredProcesses: SysmonAppModel.filterAndSortProcesses(
        root.service ? root.service.processes : [],
        { query: root.searchQuery, kind: root.kindFilter, sortBy: root.sortBy }
    )

    readonly property var _selectedProc: {
        const list = root._filteredProcesses;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && Number(list[i].pid) === root.selectedPid) {
                return list[i];
            }
        }
        return null;
    }

    readonly property bool _canSignalSelected: root._selectedProc !== null
        && SysmonAppModel.canSafelySignalProcess(
            root._selectedProc,
            root.service ? root.service.shellPid : 0,
            root.service ? root.service.selfPid : 0
        )

    // 1. Process-Tab-ONLY Search Input (RecessedWell)
    RecessedWell {
        id: searchWell
        width: parent.width
        height: Profile.isTablet ? 48 : 34
        fillColor: Theme.flintWell
        topBorderColor: searchInput.activeFocus ? Theme.sparkAmber : Theme.wellBorder
        bottomBorderColor: searchInput.activeFocus ? Theme.sparkAmber : Theme.wellCatchlight
        clip: true

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: "󰍉"
            color: searchInput.activeFocus ? Theme.sparkAmber : Theme.flintTextMuted
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(14)
        }

        TextInput {
            id: searchInput
            objectName: "sysmonProcessSearchInput"
            anchors.left: parent.left
            anchors.leftMargin: 30
            anchors.right: clearSearchBtn.visible ? clearSearchBtn.left : parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.chalkText
            selectionColor: Theme.sparkAmber
            selectedTextColor: Theme.inkOnChalk
            font.family: Theme.fontSans
            font.pixelSize: Theme.px(13)
            clip: true
            Accessible.role: Accessible.EditableText
            Accessible.name: Strings.t("sysmon.processes.searchAria", Config.locale)
            onTextChanged: root.searchQuery = text

            Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                visible: searchInput.text.length === 0
                text: Strings.t("sysmon.processes.searchPlaceholder", Config.locale)
                color: Theme.flintTextMuted
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(12)
                elide: Text.ElideRight
            }
        }

        Item {
            id: clearSearchBtn
            visible: searchInput.text.length > 0
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Profile.isTablet ? 48 : 30
            height: parent.height

            Text {
                anchors.centerIn: parent
                text: "󰅖"
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(13)
            }

            TapHandler {
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: root.clearSearch()
            }
        }
    }

    // 2. Category Filter + Sort Chips
    Flow {
        id: chipFlow
        width: parent.width
        spacing: 6

        Repeater {
            model: [
                { id: "all", key: "sysmon.processes.filter.all" },
                { id: "app", key: "sysmon.processes.filter.app" },
                { id: "droidloom", key: "sysmon.processes.filter.droidloom" },
                { id: "system", key: "sysmon.processes.filter.system" }
            ]

            delegate: InlayBadge {
                id: kindChip
                required property var modelData
                maxWidth: Math.max(60, chipFlow.width)
                text: Strings.t(kindChip.modelData.key, Config.locale)
                uppercase: false
                active: root.kindFilter === kindChip.modelData.id
                clickable: true
                fontPixelSize: Theme.px(11)
                horizontalPadding: 9
                verticalPadding: Profile.isTablet ? 10 : 4
                onClicked: root.kindFilter = kindChip.modelData.id
            }
        }

        Repeater {
            model: [
                { id: "cpu", key: "sysmon.processes.sort.cpu" },
                { id: "mem", key: "sysmon.processes.sort.mem" },
                { id: "name", key: "sysmon.processes.sort.name" }
            ]

            delegate: InlayBadge {
                id: sortChip
                required property var modelData
                maxWidth: Math.max(60, chipFlow.width)
                text: Strings.t(sortChip.modelData.key, Config.locale)
                uppercase: false
                active: root.sortBy === sortChip.modelData.id
                clickable: true
                fontPixelSize: Theme.px(11)
                horizontalPadding: 9
                verticalPadding: Profile.isTablet ? 10 : 4
                activeFillColor: Theme.sparkAmber
                activeTextColor: Theme.inkOnChalk
                borderColor: active ? Theme.sparkAmber : Theme.controlBorder
                onClicked: root.sortBy = sortChip.modelData.id
            }
        }
    }

    // 3. Selected Process Inspector Card
    ChamferSurface {
        id: inspectorCard
        objectName: "sysmonProcessInspector"
        visible: root._selectedProc !== null
        width: parent.width
        implicitHeight: inspCol.implicitHeight + 20
        height: visible ? implicitHeight : 0
        clip: true
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintPlate
        borderColor: Theme.sparkAmber
        borderWidth: Theme.borderWidth
        insetHairline: true

        Column {
            id: inspCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 6

            Row {
                width: parent.width
                spacing: 8

                Text {
                    width: Math.max(60, parent.width - 90)
                    text: root._selectedProc
                        ? (String(root._selectedProc.name || "—") + "  [PID " + Number(root._selectedProc.pid) + "]")
                        : ""
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(12)
                    font.weight: Font.Bold
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                }

                Text {
                    width: 82
                    horizontalAlignment: Text.AlignRight
                    text: root._selectedProc ? String(root._selectedProc.kind || "system").toUpperCase() : ""
                    color: Theme.sparkAmber
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
            }

            Text {
                visible: !!(root._selectedProc && String(root._selectedProc.unit || "").length > 0)
                width: parent.width
                text: "unit: " + (root._selectedProc ? String(root._selectedProc.unit || "") : "")
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                text: root._selectedProc ? String(root._selectedProc.cmdline || root._selectedProc.name || "—") : ""
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                wrapMode: Text.WrapAnywhere
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            Flow {
                width: parent.width
                spacing: 8

                InlayBadge {
                    visible: !root._canSignalSelected
                    maxWidth: Math.max(80, inspCol.width)
                    text: Strings.t("sysmon.processes.protected", Config.locale)
                    uppercase: false
                    active: false
                    fontPixelSize: Theme.px(11)
                    horizontalPadding: 8
                    verticalPadding: 4
                    inactiveFillColor: Theme.flintWell
                    inactiveTextColor: Theme.flintTextMuted
                    borderColor: Theme.hairlineOuter
                }

                InlayBadge {
                    objectName: "sysmonSendSigtermBtn"
                    visible: root._canSignalSelected
                    maxWidth: Math.max(80, inspCol.width)
                    text: Strings.t("sysmon.processes.sendSigterm", Config.locale)
                    uppercase: false
                    active: false
                    clickable: true
                    fontPixelSize: Theme.px(11)
                    horizontalPadding: 10
                    verticalPadding: Profile.isTablet ? 10 : 5
                    inactiveFillColor: Theme.flintWell
                    inactiveTextColor: Theme.sparkAmber
                    borderColor: Theme.sparkDim
                    onClicked: {
                        if (root.service && root._selectedProc) {
                            root.service.sendSignal(root._selectedProc.pid, "SIGTERM");
                        }
                    }
                }

                InlayBadge {
                    objectName: "sysmonSendSigkillBtn"
                    visible: root._canSignalSelected
                    maxWidth: Math.max(80, inspCol.width)
                    text: root._confirmSigkill
                        ? Strings.t("sysmon.processes.confirmSigkill", Config.locale)
                        : Strings.t("sysmon.processes.sendSigkill", Config.locale)
                    uppercase: false
                    active: false
                    clickable: true
                    fontPixelSize: Theme.px(11)
                    horizontalPadding: 10
                    verticalPadding: Profile.isTablet ? 10 : 5
                    inactiveFillColor: root._confirmSigkill ? Theme.dangerFill : Theme.flintWell
                    inactiveTextColor: root._confirmSigkill ? Theme.dangerFg : Theme.dangerOxide
                    borderColor: Theme.dangerOxide
                    onClicked: {
                        if (!root._confirmSigkill) {
                            root._confirmSigkill = true;
                            sigkillResetTimer.restart();
                        } else {
                            root._confirmSigkill = false;
                            sigkillResetTimer.stop();
                            if (root.service && root._selectedProc) {
                                root.service.sendSignal(root._selectedProc.pid, "SIGKILL");
                            }
                        }
                    }
                }
            }
        }
    }

    // 4. Process List Card
    ChamferSurface {
        width: parent.width
        implicitHeight: listCol.implicitHeight + 16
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
            id: listCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 8
            spacing: 2

            // Header row
            Row {
                width: parent.width
                height: 22
                spacing: 6

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(40, parent.width - (root.width >= 480 ? 186 : 124))
                    text: "PROCESS"
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    visible: root.width >= 480
                    anchors.verticalCenter: parent.verticalCenter
                    width: 56
                    horizontalAlignment: Text.AlignRight
                    text: "PID"
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.DemiBold
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 52
                    horizontalAlignment: Text.AlignRight
                    text: "CPU"
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.DemiBold
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 60
                    horizontalAlignment: Text.AlignRight
                    text: "MEM"
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.DemiBold
                }
            }

            Text {
                visible: root._filteredProcesses.length === 0
                width: parent.width
                height: 36
                verticalAlignment: Text.AlignVCenter
                text: Strings.t("sysmon.processes.empty", Config.locale)
                color: Theme.flintTextMuted
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(12)
                elide: Text.ElideRight
            }

            Repeater {
                model: root._filteredProcesses.slice(0, 60)

                delegate: Rectangle {
                    id: procRow
                    required property var modelData
                    required property int index
                    readonly property bool isSelected: Number(procRow.modelData.pid) === root.selectedPid
                    readonly property real cpuVal: Number(procRow.modelData.cpuPercent) || 0

                    width: listCol.width
                    height: Profile.isTablet ? 44 : 32
                    radius: 0
                    clip: true
                    color: isSelected
                        ? Theme.surfaceHigh
                        : (procTap.pressed ? Theme.surfacePress : (index % 2 === 0 ? Theme.flintWell : "transparent"))
                    border.width: isSelected ? 1 : 0
                    border.color: Theme.sparkAmber

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        spacing: 6

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(40, parent.width - (root.width >= 480 ? 186 : 124))
                            text: String(procRow.modelData.name || "—")
                            color: Theme.chalkText
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(12)
                            font.weight: procRow.isSelected ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                        }

                        Text {
                            visible: root.width >= 480
                            anchors.verticalCenter: parent.verticalCenter
                            width: 56
                            horizontalAlignment: Text.AlignRight
                            text: String(Number(procRow.modelData.pid) || 0)
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(10)
                            font.features: ({ "tnum": 1 })
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 52
                            horizontalAlignment: Text.AlignRight
                            text: procRow.cpuVal.toFixed(1) + "%"
                            color: procRow.cpuVal >= 50 ? Theme.sparkAmber : Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(11)
                            font.features: ({ "tnum": 1 })
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 60
                            horizontalAlignment: Text.AlignRight
                            text: SysmonAppModel.formatCompactBytes(Number(procRow.modelData.rssBytes) || 0)
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(11)
                            font.features: ({ "tnum": 1 })
                        }
                    }

                    TapHandler {
                        id: procTap
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: root.selectPid(procRow.modelData.pid)
                    }
                }
            }
        }
    }
}
