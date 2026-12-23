pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/Strings.js" as Strings
import "../../core/SysmonAppModel.js" as SysmonAppModel
import "../../components"

// Decoupled, 3-mode responsive System Monitor & Storage Cleanup UI.
// Top toolbar is a compact live-telemetry strip ONLY — search lives strictly inside ProcessesPage.
Rectangle {
    id: root

    property var service: null
    property string activeTab: SysmonAppModel.DEFAULT_TAB
    property bool drilldownShowingDetail: false

    signal tabSelected(string tabId)
    signal closeRequested()

    color: Theme.flintBase
    focus: true

    readonly property bool isTabletContext: Profile.isTablet || Profile.isTabletDevice
    readonly property var ui: SysmonAppModel.uiMetrics(isTabletContext)

    readonly property string paneMode: SysmonAppModel.resolvePaneMode(root.width)
    readonly property bool _showSidebar: root.paneMode === "sidebar"
    readonly property bool _showRail: root.paneMode === "rail"
    readonly property bool _isDrilldown: root.paneMode === "drilldown"
    readonly property bool _showNavPane: root._showSidebar || root._showRail || (root._isDrilldown && !root.drilldownShowingDetail)
    readonly property bool _showDetailPane: root._showSidebar || root._showRail || (root._isDrilldown && root.drilldownShowingDetail)

    readonly property real _reclaimBytes: root.service ? (Number(root.service.reclaimableBytes) || 0) : 0
    readonly property bool _paused: !!(root.service && root.service.paused)
    readonly property int _intervalSec: root.service ? Math.max(1, Math.round((Number(root.service.intervalMs) || 2000) / 1000)) : 2

    readonly property string _telemetryStripText: {
        const s = root.service;
        const host = (s && s.hostInfo && s.hostInfo.hostname) ? String(s.hostInfo.hostname) : "host";
        const cpu = s ? Math.max(0, Math.min(100, Math.round(Number(s.cpuPercent) || 0))) : 0;
        const memUsed = s ? SysmonAppModel.formatCompactBytes(Number(s.memUsedBytes) || 0) : "0B";
        const memTot = s ? SysmonAppModel.formatCompactBytes(Number(s.memTotalBytes) || 0) : "0B";
        const tempC = s ? Number(s.tempCelsius) : -1;
        const freeB = (s && s.rootFs) ? SysmonAppModel.formatCompactBytes(Number(s.rootFs.availableBytes) || 0) : "0B";
        let str = host + " · CPU " + cpu + "% · RAM " + memUsed + "/" + memTot;
        if (isFinite(tempC) && tempC > 0) {
            str += " · " + Math.round(tempC) + "°C";
        }
        str += " · " + freeB;
        return str;
    }

    readonly property string _activeTabTitle: {
        for (let i = 0; i < SysmonAppModel.TABS.length; i++) {
            if (SysmonAppModel.TABS[i].id === root.activeTab) {
                return Strings.t(SysmonAppModel.TABS[i].titleKey, Config.locale);
            }
        }
        return Strings.t("sysmon.tab.overview", Config.locale);
    }

    function selectTab(tabId) {
        const norm = SysmonAppModel.isValidTab(tabId) ? String(tabId) : SysmonAppModel.DEFAULT_TAB;
        root.activeTab = norm;
        root.drilldownShowingDetail = true;
        if (root.service) {
            root.service.activeTab = norm;
        }
        detailFlick.contentY = 0;
        root.tabSelected(norm);
    }

    onActiveTabChanged: {
        if (root.service && root.service.activeTab !== root.activeTab) {
            root.service.activeTab = root.activeTab;
        }
        if (root._isDrilldown) {
            root.drilldownShowingDetail = true;
        }
    }

    Keys.onPressed: function(event) {
        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_F) {
            if (root.activeTab === "processes") {
                processesPage.focusSearch();
                event.accepted = true;
            }
        } else if (event.key === Qt.Key_Slash) {
            if (root.activeTab === "processes") {
                processesPage.focusSearch();
                event.accepted = true;
            }
        } else if (event.key === Qt.Key_Escape) {
            if (root.activeTab === "processes" && processesPage.searchQuery.length > 0) {
                processesPage.clearSearch();
                event.accepted = true;
            } else if (root._isDrilldown && root.drilldownShowingDetail) {
                root.drilldownShowingDetail = false;
                event.accepted = true;
            } else {
                root.closeRequested();
                event.accepted = true;
            }
        }
    }

    // ==================== COMPACT TOP TOOLBAR (NO SEARCH INPUT!) ====================
    Rectangle {
        id: topBar
        objectName: "sysmonTopBar"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: root.ui.topbarH
        color: Theme.flintWell
        clip: true

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: Theme.hairlineOuter
        }

        // Left: Sticky back button (drilldown detail only) + compact live telemetry strip
        Row {
            id: topLeftRow
            anchors.left: parent.left
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(40, parent.width - topRightRow.width - 24)
            spacing: 8

            TextMetrics {
                id: backLabelMetrics
                font: backLabel.font
                text: backLabel.text
            }

            Item {
                id: backBtnWrap
                objectName: "sysmonBackBtn"
                visible: root._isDrilldown && root.drilldownShowingDetail
                anchors.verticalCenter: parent.verticalCenter
                width: visible ? Math.min(132, Math.max(root.isTabletContext ? 88 : 64, Math.ceil(backLabelMetrics.advanceWidth) + 20)) : 0
                height: Math.min(root.ui.controlH, Math.max(28, topBar.height - 6))
                activeFocusOnTab: visible
                Accessible.role: Accessible.Button
                Accessible.name: Strings.t("sysmon.backAria", Config.locale)

                ChamferSurface {
                    anchors.fill: parent
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferSm
                    fillColor: backTap.pressed ? Theme.surfacePress : Theme.flintPlate
                    borderColor: backBtnWrap.activeFocus ? Theme.sparkAmber : Theme.hairlineOuter
                    borderWidth: Theme.borderWidth

                    Text {
                        id: backLabel
                        anchors.centerIn: parent
                        width: Math.max(20, parent.width - 10)
                        horizontalAlignment: Text.AlignHCenter
                        text: Strings.t("sysmon.backShort", Config.locale)
                        color: Theme.chalkText
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(root.ui.bodyPx)
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                }

                TapHandler {
                    id: backTap
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: root.drilldownShowingDetail = false
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(20, topLeftRow.width - (backBtnWrap.visible ? (backBtnWrap.width + 8) : 0))
                text: root._telemetryStripText
                color: Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.bodyPx)
                font.features: ({ "tnum": 1 })
                elide: Text.ElideRight
            }
        }

        // Right: LIVE / PAUSED toggle + sampling interval cycle (interval hidden on narrow drilldown)
        Row {
            id: topRightRow
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            InlayBadge {
                objectName: "sysmonLiveToggleBtn"
                anchors.verticalCenter: parent.verticalCenter
                maxWidth: root.isTabletContext ? 128 : 96
                height: Math.min(topBar.height - 8, Math.max(root.isTabletContext ? 42 : 26, implicitHeight))
                text: root._paused
                    ? Strings.t("sysmon.pausedBadge", Config.locale)
                    : (Strings.t("sysmon.liveBadge", Config.locale) + " " + root._intervalSec + "s")
                active: !root._paused
                showCornerNotch: !root._paused
                clickable: true
                fontPixelSize: Theme.px(root.ui.captionPx)
                horizontalPadding: root.ui.badgePadH
                verticalPadding: root.ui.badgePadV
                activeFillColor: Theme.chalkSurface
                activeTextColor: Theme.inkOnChalk
                inactiveFillColor: Theme.flintPlate
                inactiveTextColor: Theme.sparkAmber
                borderColor: root._paused ? Theme.sparkDim : Theme.chalkSurface
                onClicked: {
                    if (root.service && typeof root.service.togglePaused === "function") {
                        root.service.togglePaused();
                    }
                }
            }

            InlayBadge {
                objectName: "sysmonIntervalCycleBtn"
                visible: !root._isDrilldown
                anchors.verticalCenter: parent.verticalCenter
                maxWidth: root.isTabletContext ? 84 : 72
                height: Math.min(topBar.height - 8, Math.max(root.isTabletContext ? 42 : 26, implicitHeight))
                text: root._intervalSec + "s"
                active: false
                clickable: true
                fontPixelSize: Theme.px(root.ui.captionPx)
                horizontalPadding: root.ui.badgePadH
                verticalPadding: root.ui.badgePadV
                onClicked: {
                    if (root.service && typeof root.service.cycleInterval === "function") {
                        root.service.cycleInterval();
                    }
                }
            }
        }
    }

    // ==================== BODY AREA ====================
    Item {
        id: bodyArea
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: topBar.bottom
        anchors.bottom: parent.bottom

        // Navigation Pane: 226px sidebar (>=720), 56px rail (520..719), or full-width drilldown (<520)
        RecessedWell {
            id: navPane
            objectName: "sysmonNavPane"
            visible: root._showNavPane
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: root._showSidebar ? root.ui.sidebarW : (root._showRail ? root.ui.railW : parent.width)
            fillColor: Theme.flintWell
            topBorderColor: Theme.wellBorder
            bottomBorderColor: Theme.wellBorder
            clip: true

            Rectangle {
                visible: root._showSidebar || root._showRail
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 1
                color: Theme.hairlineOuter
            }

            Flickable {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: hostMetaBox.visible ? hostMetaBox.top : parent.bottom
                anchors.margins: root._showRail ? 4 : 8
                contentHeight: navCol.implicitHeight
                clip: true
                boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds
                boundsMovement: Flickable.FollowBoundsBehavior
                flickDeceleration: Theme.flickDeceleration
                maximumFlickVelocity: Theme.flickMaxVelocity
                rebound: Transition {
                    NumberAnimation {
                        properties: "x,y"
                        duration: Theme.elasticReboundMs
                        easing.type: Easing.OutQuint
                    }
                }

                Column {
                    id: navCol
                    width: parent.width
                    spacing: 4

                    Repeater {
                        model: SysmonAppModel.TABS

                        delegate: ChamferSurface {
                            id: navItem
                            required property var modelData
                            readonly property bool isCurrent: root.activeTab === navItem.modelData.id
                            readonly property bool isCleanup: navItem.modelData.id === "cleanup"

                            objectName: "sysmonNav_" + navItem.modelData.id
                            width: navCol.width
                            height: root.ui.navRowH
                            clip: true
                            chamferTL: false
                            chamferTR: true
                            chamferBL: false
                            chamferBR: false
                            chamferSize: Theme.chamferSm
                            fillColor: isCurrent
                                ? Theme.chalkSurface
                                : (navTap.pressed ? Theme.surfacePress : ((!Profile.isTablet && navHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate))
                            borderColor: isCurrent ? Theme.chalkSurface : Theme.hairlineOuter
                            borderWidth: Theme.borderWidth
                            cornerNotch: isCurrent
                            sparkColor: Theme.sparkAmber

                            // Rail mode: centered icon + optional amber dot on Cleanup
                            Item {
                                visible: root._showRail
                                anchors.fill: parent

                                Text {
                                    anchors.centerIn: parent
                                    text: String(navItem.modelData.icon || "")
                                    color: navItem.isCurrent ? Theme.inkOnChalk : Theme.chalkText
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(root.ui.iconPx)
                                }

                                Rectangle {
                                    visible: navItem.isCleanup && root._reclaimBytes > 0
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: 6
                                    width: 6
                                    height: 6
                                    radius: 0
                                    color: Theme.sparkAmber
                                }
                            }

                            // Sidebar / Drilldown mode: icon + title + optional compact amber reclaimable badge
                            Row {
                                visible: !root._showRail
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 8

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: root.isTabletContext ? 24 : 18
                                    text: String(navItem.modelData.icon || "")
                                    color: navItem.isCurrent ? Theme.inkOnChalk : Theme.sparkAmber
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(root.ui.iconPx)
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(40, parent.width - (root.isTabletContext ? 32 : 26) - (reclaimPill.visible ? (reclaimPill.width + 8) : 0))
                                    text: Strings.t(navItem.modelData.titleKey, Config.locale)
                                    color: navItem.isCurrent ? Theme.inkOnChalk : Theme.chalkText
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(root.ui.titlePx)
                                    font.weight: navItem.isCurrent ? Font.Bold : Font.Medium
                                    elide: Text.ElideRight
                                }

                                InlayBadge {
                                    id: reclaimPill
                                    visible: navItem.isCleanup && root._reclaimBytes > 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    maxWidth: root.isTabletContext ? 74 : 58
                                    text: SysmonAppModel.formatCompactBytes(root._reclaimBytes)
                                    uppercase: false
                                    active: false
                                    fontPixelSize: Theme.px(root.ui.captionPx)
                                    horizontalPadding: root.isTabletContext ? 8 : 5
                                    verticalPadding: root.isTabletContext ? 4 : 2
                                    inactiveFillColor: navItem.isCurrent ? Theme.inkOnChalk : Theme.sparkDim
                                    inactiveTextColor: Theme.sparkAmber
                                    borderColor: Theme.sparkAmber
                                }
                            }

                            HoverHandler {
                                id: navHover
                                enabled: !Profile.isTablet
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                id: navTap
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: root.selectTab(navItem.modelData.id)
                            }
                        }
                    }
                }
            }

            // Bottom host / kernel / Nix-gen metadata box (sidebar only)
            Rectangle {
                id: hostMetaBox
                visible: root._showSidebar
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 8
                height: visible ? (metaCol.implicitHeight + 12) : 0
                color: Theme.flintBase
                border.width: 1
                border.color: Theme.hairlineInner
                clip: true

                Column {
                    id: metaCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 6
                    spacing: 2

                    Text {
                        width: parent.width
                        text: (root.service && root.service.hostInfo && root.service.hostInfo.hostname)
                            ? String(root.service.hostInfo.hostname)
                            : "pale-flint"
                        color: Theme.chalkText
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(root.ui.bodyPx)
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        text: (root.service && root.service.hostInfo && root.service.hostInfo.kernel)
                            ? String(root.service.hostInfo.kernel)
                            : ""
                        color: Theme.flintTextMuted
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(root.ui.captionPx)
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        text: {
                            const s = root.service;
                            const up = (s && s.hostInfo) ? SysmonAppModel.formatUptime(s.hostInfo.uptimeSec) : "0m";
                            const gen = s ? (Number(s.nixGeneration) || 0) : 0;
                            return "up " + up + (gen > 0 ? (" · Nix #" + gen) : "");
                        }
                        color: Theme.sparkAmber
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(root.ui.captionPx)
                        font.features: ({ "tnum": 1 })
                        elide: Text.ElideRight
                    }
                }
            }
        }

        // Detail Pane
        Item {
            id: detailPane
            objectName: "sysmonDetailPane"
            visible: root._showDetailPane
            anchors.left: (root._showSidebar || root._showRail) ? navPane.right : parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            clip: true

            Flickable {
                id: detailFlick
                anchors.fill: parent
                anchors.margins: root._isDrilldown ? 12 : root.ui.detailMargin
                contentWidth: width
                contentHeight: detailStack.implicitHeight + 16
                clip: true
                boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds
                boundsMovement: Flickable.FollowBoundsBehavior
                flickDeceleration: Theme.flickDeceleration
                maximumFlickVelocity: Theme.flickMaxVelocity
                rebound: Transition {
                    NumberAnimation {
                        properties: "x,y"
                        duration: Theme.elasticReboundMs
                        easing.type: Easing.OutQuint
                    }
                }

                Column {
                    id: detailStack
                    width: detailFlick.width
                    spacing: 0

                    Text {
                        id: pageHeading
                        objectName: "sysmonPageHeading"
                        width: detailStack.width
                        bottomPadding: root.ui.sectionGap
                        text: root._activeTabTitle
                        color: Theme.chalkText
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(root.ui.headingPx)
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }

                    OverviewPage {
                        id: overviewPage
                        objectName: "sysmonOverviewPage"
                        visible: root.activeTab === "overview"
                        width: detailStack.width
                        service: root.service
                        paneMode: root.paneMode
                        onOpenCleanupRequested: root.selectTab("cleanup")
                        onSelectProcessRequested: function(pid) {
                            processesPage.selectPid(pid);
                            root.selectTab("processes");
                        }
                    }

                    ResourcesPage {
                        id: resourcesPage
                        objectName: "sysmonResourcesPage"
                        visible: root.activeTab === "resources"
                        width: detailStack.width
                        service: root.service
                        paneMode: root.paneMode
                    }

                    ProcessesPage {
                        id: processesPage
                        objectName: "sysmonProcessesPage"
                        visible: root.activeTab === "processes"
                        width: detailStack.width
                        service: root.service
                        paneMode: root.paneMode
                    }

                    StoragePage {
                        id: storagePage
                        objectName: "sysmonStoragePage"
                        visible: root.activeTab === "storage"
                        width: detailStack.width
                        service: root.service
                        paneMode: root.paneMode
                        onOpenCleanupRequested: root.selectTab("cleanup")
                    }

                    CleanupPage {
                        id: cleanupPage
                        objectName: "sysmonCleanupPage"
                        visible: root.activeTab === "cleanup"
                        width: detailStack.width
                        service: root.service
                        paneMode: root.paneMode
                    }
                }
            }
        }
    }
}
