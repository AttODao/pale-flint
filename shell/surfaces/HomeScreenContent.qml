pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Shapes
import "../core"
import "../compositor"
import "../components"
import "../core/ListUtil.js" as ListUtil
import "../core/HomeLayoutModel.js" as HomeLayoutModel
import "../core/HomeDrawerModel.js" as HomeDrawerModel
import "../core/DateFormat.js" as DateFormat
import "../core/ClockCalendarModel.js" as ClockCal
import "../core/ChamferGeometry.js" as ChamferGeometry

// Architectural Mineral Home Screen content, decoupled from PanelWindow/WlrLayershell
// so qmltestrunner can verify widgets, folder tabs, A->Z drawer, looping swipe,
// pull-to-Spotlight, and long-press menu z-layering offscreen.
Item {
    id: root

    property var appRegistry: null
    property var mprisService: null
    property var powerService: null
    property var notificationService: null
    property var dockController: null
    property var droidloomService: null
    property var clockCalendarService: null
    property var calendarEvents: []
    readonly property bool _useUnifiedCal: !!(clockCalendarService && clockCalendarService.connected)
    readonly property var effectiveCalendarEvents: {
        if (!_useUnifiedCal) return ListUtil.toArray(root.calendarEvents);
        const raw = ListUtil.toArray(clockCalendarService.events);
        const nowSec = Math.floor(Date.now() / 1000);
        const todayStart = new Date();
        todayStart.setHours(0, 0, 0, 0);
        const minSec = Math.floor(todayStart.getTime() / 1000);
        const upcoming = [];
        for (let i = 0; i < raw.length; i++) {
            const ev = raw[i];
            if (!ev) continue;
            const endUtc = Number(ev.endUtc || ev.startUtc || 0);
            if (endUtc > 0 && endUtc < Math.min(nowSec, minSec)) continue;
            upcoming.push({
                time: ev.allDay ? "終日" : String(ev.startTime || ev.time || ""),
                title: String(ev.title || ev.summary || ""),
                color: ev.color ? String(ev.color) : ClockCal.mineralColor(ev.colorToken),
                startUtc: Number(ev.startUtc || 0)
            });
        }
        upcoming.sort(function(a, b) { return a.startUtc - b.startUtc; });
        return upcoming;
    }
    property bool isHomeVisible: true
    property bool tailscaleConnected: false
    property string weatherSummary: ""
    property int attosJobsRunning: 0
    property var attosJobsHistory: []
    property var _recordedJobsSamples: []
    property int selectedAppIndex: -1

    property string activeTab: "ALL"
    property int currentPage: 0
    property var activeFolder: null
    property var quickActionApp: null
    property bool confirmingUninstall: false
    property string uninstallBannerText: ""
    property string uninstallingAppName: ""

    property var _quickActionAnchorRect: null
    property real _tabGapStart: -1
    property real _tabGapEnd: -1
    property real _tabSlideOffset: 0
    property bool _syncingTabFromPage: false
    property bool _syncingPageFromTab: false
    property real _spotlightStartX: 0
    property real _spotlightStartY: 0
    property bool _spotlightFired: false
    property bool _swipeFired: false
    property real _swipeStartX: 0
    property real _swipeStartY: 0

    signal calendarRequested()
    signal notificationsRequested()
    signal attosJobsRequested()
    signal spotlightRequested()
    signal appLaunched(string appId)
    signal launchActionRequested(string appId, string action)

    readonly property bool isPortrait: Profile.isPortrait || (height > width && width > 0)
    readonly property bool showAndroidBadge: !Config.tablet || !Config.tablet.droidloom || Config.tablet.droidloom.showAndroidBadge !== false

    readonly property var metrics: HomeLayoutModel.layoutMetrics(
        width > 0 ? width : (isPortrait ? 1068 : 1600),
        height > 0 ? height : (isPortrait ? 1600 : 1068),
        isPortrait,
        Profile.navBarHeight,
        (Config.tablet && Config.tablet.homeGrid) ? Config.tablet.homeGrid : null
    )

    readonly property var drawerTabMetrics: HomeDrawerModel.tabMetrics(Profile.isTablet)
    readonly property bool droidloomEnabled: !!(Config.tablet && Config.tablet.droidloom && Config.tablet.droidloom.enabled === true)

    readonly property var configuredWidgets: {
        const list = Config.tablet ? ListUtil.toArray(Config.tablet.homeWidgets) : [];
        return list.length > 0 ? list : HomeLayoutModel.DEFAULT_WIDGETS;
    }

    readonly property var widgetPlan: HomeLayoutModel.widgetLayout(
        configuredWidgets,
        metrics.contentWidth,
        isPortrait,
        Theme.fontScale
    )

    readonly property var rawApps: appRegistry ? ListUtil.toArray(appRegistry.apps) : []
    readonly property var tabCounts: HomeDrawerModel.computeTabCounts(rawApps)
    readonly property var drawerTabs: HomeDrawerModel.visibleTabs(droidloomEnabled, tabCounts)
    readonly property var drawerTabIds: HomeDrawerModel.visibleTabIds(droidloomEnabled, tabCounts)
    readonly property var drawerApps: HomeDrawerModel.filterAndSortApps(rawApps, activeTab)

    onDrawerTabIdsChanged: {
        if (drawerTabIds.indexOf(activeTab) === -1) {
            activeTab = drawerTabIds.length > 0 ? drawerTabIds[0] : "ALL";
        }
    }

    readonly property bool isQuickActionAppPinned: {
        if (!quickActionApp || !quickActionApp.id) return false;
        const appId = String(quickActionApp.id);
        if (dockController && typeof dockController.isPinned === "function") {
            const pins = dockController.pinnedApps;
            return pins !== undefined && !!dockController.isPinned(appId);
        }
        return false;
    }

    readonly property var contextMenuItems: quickActionApp
        ? HomeDrawerModel.drawerContextMenuItems(quickActionApp, isQuickActionAppPinned, Config.locale)
        : []

    readonly property int drawerColumns: Math.max(1, metrics.appColumns)
    readonly property real mprisProgress: {
        if (!mprisService || !mprisService.activePlayer) return 0;
        const p = mprisService.activePlayer;
        const len = Number(p.length || 0);
        const pos = Number(p.position || 0);
        if (!(len > 0) || isNaN(pos)) return 0;
        return Math.max(0, Math.min(1, pos / len));
    }

    onAttosJobsRunningChanged: {
        const next = root._recordedJobsSamples.slice(-11);
        next.push(Math.max(0, Number(root.attosJobsRunning) || 0));
        root._recordedJobsSamples = next;
    }

    readonly property var jobsSparkPoints: {
        const ext = ListUtil.toArray(root.attosJobsHistory);
        return ext.length >= 2 ? ext : root._recordedJobsSamples;
    }

    readonly property bool _drawerHasGap: root._tabGapStart >= 0 && root._tabGapEnd > root._tabGapStart

    property string clockTime: DateFormat.formatTime(new Date())
    property string clockDate: DateFormat.formatJaDate(new Date())

    focus: root.isHomeVisible

    Keys.onTabPressed: function(event) {
        if (root.activeFolder === null && root.quickActionApp === null) {
            root.stepTab(1);
            root.selectedAppIndex = -1;
            event.accepted = true;
        }
    }
    Keys.onBacktabPressed: function(event) {
        if (root.activeFolder === null && root.quickActionApp === null) {
            root.stepTab(-1);
            root.selectedAppIndex = -1;
            event.accepted = true;
        }
    }
    Keys.onLeftPressed: function(event) {
        if (root.activeFolder === null && root.quickActionApp === null && root.drawerApps.length > 0) {
            root.selectedAppIndex = root.selectedAppIndex <= 0 ? (root.drawerApps.length - 1) : (root.selectedAppIndex - 1);
            drawerGrid.positionViewAtIndex(root.selectedAppIndex, GridView.Contain);
            event.accepted = true;
        }
    }
    Keys.onRightPressed: function(event) {
        if (root.activeFolder === null && root.quickActionApp === null && root.drawerApps.length > 0) {
            root.selectedAppIndex = root.selectedAppIndex < 0 ? 0 : (root.selectedAppIndex + 1) % root.drawerApps.length;
            drawerGrid.positionViewAtIndex(root.selectedAppIndex, GridView.Contain);
            event.accepted = true;
        }
    }
    Keys.onUpPressed: function(event) {
        if (root.activeFolder === null && root.quickActionApp === null && root.drawerApps.length > 0) {
            const cols = Math.max(1, root.drawerColumns);
            root.selectedAppIndex = root.selectedAppIndex < 0 ? 0 : Math.max(0, root.selectedAppIndex - cols);
            drawerGrid.positionViewAtIndex(root.selectedAppIndex, GridView.Contain);
            event.accepted = true;
        }
    }
    Keys.onDownPressed: function(event) {
        if (root.activeFolder === null && root.quickActionApp === null && root.drawerApps.length > 0) {
            const cols = Math.max(1, root.drawerColumns);
            root.selectedAppIndex = root.selectedAppIndex < 0 ? 0 : Math.min(root.drawerApps.length - 1, root.selectedAppIndex + cols);
            drawerGrid.positionViewAtIndex(root.selectedAppIndex, GridView.Contain);
            event.accepted = true;
        }
    }
    Keys.onReturnPressed: function(event) {
        if (root.activeFolder === null && root.quickActionApp === null && root.selectedAppIndex >= 0 && root.selectedAppIndex < root.drawerApps.length) {
            root._launch(root.drawerApps[root.selectedAppIndex]);
            event.accepted = true;
        }
    }
    Keys.onEnterPressed: function(event) {
        if (root.activeFolder === null && root.quickActionApp === null && root.selectedAppIndex >= 0 && root.selectedAppIndex < root.drawerApps.length) {
            root._launch(root.drawerApps[root.selectedAppIndex]);
            event.accepted = true;
        }
    }
    Keys.onSpacePressed: function(event) {
        if (root.activeFolder === null && root.quickActionApp === null && root.selectedAppIndex >= 0 && root.selectedAppIndex < root.drawerApps.length) {
            root._launch(root.drawerApps[root.selectedAppIndex]);
            event.accepted = true;
        }
    }

    Keys.onEscapePressed: function(event) {
        if (root.confirmingUninstall) {
            root.confirmingUninstall = false;
            event.accepted = true;
        } else if (root.quickActionApp !== null) {
            root.closeQuickActions();
            event.accepted = true;
        } else if (root.activeFolder !== null) {
            root.closeFolder();
            event.accepted = true;
        }
    }

    onActiveTabChanged: {
        const ids = root.drawerTabIds;
        const idx = HomeDrawerModel.tabIndex(activeTab, ids);
        const canonical = ids[idx];
        if (canonical !== activeTab) {
            activeTab = canonical;
            return;
        }
        if (!_syncingTabFromPage && currentPage !== idx) {
            _syncingPageFromTab = true;
            currentPage = idx;
            _syncingPageFromTab = false;
        }
        Qt.callLater(function() {
            root._scrollActiveTabIntoView();
            root._updateActiveTabGap();
        });
    }

    onCurrentPageChanged: {
        const ids = root.drawerTabIds;
        const maxIdx = ids.length - 1;
        const clamped = Math.max(0, Math.min(maxIdx, currentPage));
        if (clamped !== currentPage) {
            currentPage = clamped;
            return;
        }
        if (!_syncingPageFromTab) {
            const targetTab = ids[clamped];
            if (activeTab !== targetTab) {
                _syncingTabFromPage = true;
                activeTab = targetTab;
                _syncingTabFromPage = false;
            }
        }
    }

    onIsHomeVisibleChanged: {
        if (!isHomeVisible) {
            activeFolder = null;
            quickActionApp = null;
            confirmingUninstall = false;
            _quickActionAnchorRect = null;
            _spotlightFired = false;
            _swipeFired = false;
        } else {
            const now = new Date();
            clockTime = DateFormat.formatTime(now);
            clockDate = DateFormat.formatJaDate(now);
            Qt.callLater(root._updateActiveTabGap);
        }
    }

    onWidthChanged: Qt.callLater(root._updateActiveTabGap)
    onHeightChanged: Qt.callLater(root._updateActiveTabGap)
    onDrawerTabMetricsChanged: Qt.callLater(root._updateActiveTabGap)

    Connections {
        target: (root.droidloomService && typeof root.droidloomService.objectName === "string")
            ? root.droidloomService
            : null
        function onUninstallFinished(appId, ok, message) {
            root.uninstallingAppName = "";
            if (ok) {
                root.uninstallBannerText = "";
            } else {
                root.uninstallBannerText = String(message || (appId + " をアンインストールできませんでした。Droidloom デーモンの状態を確認してください。"));
            }
        }
    }

    Timer {
        interval: 15000
        repeat: true
        running: root.visible && root.isHomeVisible
        onTriggered: {
            const now = new Date();
            root.clockTime = DateFormat.formatTime(now);
            root.clockDate = DateFormat.formatJaDate(now);
        }
    }

    NumberAnimation {
        id: tabSlideAnim
        target: root
        property: "_tabSlideOffset"
        to: 0
        duration: Theme.snapFastMs
        easing.type: Easing.OutCubic
    }

    function setActiveTab(tabId, slideDir) {
        const ids = root.drawerTabIds;
        const nextIdx = HomeDrawerModel.tabIndex(tabId, ids);
        const nextTab = ids[nextIdx];
        if (nextTab === activeTab) return false;
        const prevIdx = HomeDrawerModel.tabIndex(activeTab, ids);
        const dir = (slideDir !== undefined && slideDir !== 0) ? (slideDir > 0 ? 1 : -1) : (nextIdx > prevIdx ? 1 : -1);
        tabSlideAnim.stop();
        _tabSlideOffset = Theme.reducedMotion ? 0 : (dir > 0 ? 22 : -22);
        activeTab = nextTab;
        if (drawerGrid) {
            drawerGrid.contentY = 0;
        }
        if (!Theme.reducedMotion && _tabSlideOffset !== 0) {
            tabSlideAnim.restart();
        } else {
            _tabSlideOffset = 0;
        }
        return true;
    }

    function stepTab(delta) {
        const d = Number(delta) || 0;
        if (d === 0) return false;
        return setActiveTab(HomeDrawerModel.stepTabLoop(activeTab, d, root.drawerTabIds), d > 0 ? 1 : -1);
    }

    function handleDrawerSwipe(dx, dy) {
        if (_swipeFired) return false;
        const delta = HomeDrawerModel.classifyDrawerSwipe(dx, dy);
        if (delta !== 0) {
            _swipeFired = true;
            stepTab(delta);
            return true;
        }
        return false;
    }

    function nextPage() {
        stepTab(1);
    }

    function prevPage() {
        stepTab(-1);
    }

    function openFolder(folderEntry) {
        quickActionApp = null;
        confirmingUninstall = false;
        _quickActionAnchorRect = null;
        activeFolder = HomeLayoutModel.expandFolder(folderEntry);
    }

    function closeFolder() {
        activeFolder = null;
    }

    function openQuickActions(appEntry, anchorRect) {
        if (!appEntry || appEntry.isFolder) return;
        activeFolder = null;
        confirmingUninstall = false;
        _quickActionAnchorRect = (anchorRect && anchorRect.width > 0 && anchorRect.height > 0)
            ? {
                x: Number(anchorRect.x) || 0,
                y: Number(anchorRect.y) || 0,
                width: Number(anchorRect.width) || 0,
                height: Number(anchorRect.height) || 0
            }
            : null;
        quickActionApp = appEntry.app || appEntry;
    }

    function closeQuickActions() {
        confirmingUninstall = false;
        _quickActionAnchorRect = null;
        quickActionApp = null;
    }

    function dismissUninstallError() {
        uninstallBannerText = "";
        if (droidloomService && typeof droidloomService.clearUninstallError === "function") {
            droidloomService.clearUninstallError();
        }
    }

    function _scrollActiveTabIntoView() {
        if (!tabRepeater || !tabFlick) return;
        const idx = HomeDrawerModel.tabIndex(activeTab, root.drawerTabIds);
        const item = tabRepeater.itemAt(idx);
        if (!item) return;
        const left = item.x;
        const right = item.x + item.width;
        const maxScroll = Math.max(0, tabFlick.contentWidth - tabFlick.width);
        if (left < tabFlick.contentX) {
            tabFlick.contentX = Math.max(0, left);
        } else if (right > tabFlick.contentX + tabFlick.width) {
            tabFlick.contentX = Math.min(maxScroll, right - tabFlick.width);
        }
    }

    function _updateActiveTabGap() {
        if (!tabRepeater || !drawerFrame || !tabFlick || drawerFrame.width <= 0) {
            _tabGapStart = -1;
            _tabGapEnd = -1;
            return;
        }
        const idx = HomeDrawerModel.tabIndex(activeTab, root.drawerTabIds);
        const item = tabRepeater.itemAt(idx);
        if (!item || item.width <= 0) {
            _tabGapStart = -1;
            _tabGapEnd = -1;
            return;
        }
        const pt = item.mapToItem(drawerFrame, 0, 0);
        const halfBorder = Theme.borderWidth * 0.5;
        const leftEdge = pt.x;
        const rightEdge = pt.x + item.width;
        const visClipRight = Math.min(drawerFrame.width, tabFlick.x + tabFlick.width);
        const visClipLeft = Math.max(0, tabFlick.x);
        if (rightEdge <= visClipLeft + halfBorder || leftEdge >= visClipRight - halfBorder) {
            _tabGapStart = -1;
            _tabGapEnd = -1;
            return;
        }
        const clampedLeft = Math.max(visClipLeft, leftEdge);
        const clampedRight = Math.min(visClipRight, rightEdge);
        const gs = clampedLeft + (leftEdge >= visClipLeft ? halfBorder : 0);
        const ge = clampedRight - (rightEdge <= visClipRight ? halfBorder : 0);
        if (ge <= gs + 1) {
            _tabGapStart = -1;
            _tabGapEnd = -1;
            return;
        }
        _tabGapStart = Math.max(halfBorder, gs);
        _tabGapEnd = Math.min(drawerFrame.width - halfBorder, ge);
    }

    function _checkSpotlightPull(dx, dy) {
        if (_spotlightFired) return false;
        if (HomeLayoutModel.shouldTriggerSpotlightPull(dx, dy)) {
            _spotlightFired = true;
            spotlightRequested();
            return true;
        }
        return false;
    }

    function _launch(appEntry) {
        if (!appEntry) return;
        const target = appEntry.app || appEntry;
        if (appRegistry) {
            appRegistry.launchApp(target);
        } else if (target.id) {
            CompositorAdapter.execApp(target.execString || target.id);
        }
        closeQuickActions();
        closeFolder();
        appLaunched(String(target.id || ""));
    }

    function _launchQuickAction(action) {
        const target = quickActionApp;
        if (!target) return;
        const appId = String(target.id || "");
        if (action === "toggle-pin") {
            if (dockController && typeof dockController.togglePinApp === "function" && appId.length > 0) {
                dockController.togglePinApp(appId);
            }
            closeQuickActions();
            return;
        }
        if (action === "uninstall") {
            if (target.isAndroid) {
                confirmingUninstall = true;
            }
            return;
        }
        if (appRegistry && typeof appRegistry.launchWithIntent === "function") {
            appRegistry.launchWithIntent(target, action);
        } else if (appRegistry && typeof appRegistry.launchApp === "function") {
            appRegistry.launchApp(target);
        } else if (appId.length > 0) {
            CompositorAdapter.execApp(target.execString || appId);
        }
        launchActionRequested(appId, action);
        closeQuickActions();
        closeFolder();
        appLaunched(appId);
    }

    function _executeUninstall() {
        const target = quickActionApp;
        if (!target || !target.isAndroid) {
            closeQuickActions();
            return false;
        }
        if (!droidloomService || typeof droidloomService.uninstallApp !== "function") {
            uninstallBannerText = "Droidloom サービスに接続できません。サービスが起動しているか確認してください。";
            closeQuickActions();
            return false;
        }
        const ok = !!droidloomService.uninstallApp(target);
        if (!ok) {
            uninstallingAppName = "";
            uninstallBannerText = String(droidloomService.lastUninstallError || (String(target.name || target.id) + " のアンインストールを開始できませんでした。"));
        } else {
            uninstallBannerText = "";
            uninstallingAppName = String(target.name || target.id);
        }
        closeQuickActions();
        return ok;
    }

    // Main content container strictly inset from StatusBar, Dock, and NavBar.
    Item {
        id: homeWrap
        objectName: "homeWrap"
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: root.metrics.topMargin
        anchors.bottomMargin: root.metrics.bottomMargin
        anchors.leftMargin: root.metrics.sideMargin
        anchors.rightMargin: root.metrics.sideMargin
        opacity: root.isHomeVisible ? 1.0 : 0.0
        scale: root.isHomeVisible ? 1.0 : 0.96
        enabled: root.isHomeVisible

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.reducedMotion ? 0 : Theme.panelTransitionMs
                easing.type: Easing.OutQuart
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: Theme.reducedMotion ? 0 : Theme.panelTransitionMs
                easing.type: Easing.OutQuart
            }
        }

        // Upper-band pull-to-Spotlight zone (avoids stealing vertical scroll inside drawerGrid).
        Item {
            id: upperSpotlightZone
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: drawerSection.top
            z: 2

            DragHandler {
                id: spotlightDrag
                objectName: "homeSpotlightDrag"
                target: null
                enabled: root.isHomeVisible && root.activeFolder === null && root.quickActionApp === null
                xAxis.enabled: false
                yAxis.enabled: true
                dragThreshold: 12
                grabPermissions: PointerHandler.CanTakeOverFromAnything
                acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Mouse | PointerDevice.Stylus

                onActiveChanged: {
                    if (active) {
                        root._spotlightStartX = centroid.pressPosition.x;
                        root._spotlightStartY = centroid.pressPosition.y;
                        root._spotlightFired = false;
                        root._checkSpotlightPull(
                            centroid.position.x - root._spotlightStartX,
                            centroid.position.y - root._spotlightStartY
                        );
                    } else {
                        root._spotlightFired = false;
                    }
                }

                onActiveTranslationChanged: {
                    if (!active) return;
                    root._checkSpotlightPull(
                        centroid.position.x - root._spotlightStartX,
                        centroid.position.y - root._spotlightStartY
                    );
                }
            }
        }

        // ==================== UPPER WIDGET BAND ====================
        Item {
            id: widgetArea
            objectName: "homeWidgetArea"
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: root.widgetPlan.totalHeight
            z: 3

            Repeater {
                model: root.widgetPlan.items

                delegate: Item {
                    id: wSlot
                    required property var modelData

                    x: wSlot.modelData.x
                    y: wSlot.modelData.y
                    width: wSlot.modelData.width
                    height: wSlot.modelData.height

                    // Pale Chalk Clock / Date / Tailscale / Battery inlay card
                    ChamferSurface {
                        visible: wSlot.modelData.id === "clock"
                        anchors.fill: parent
                        chamferSize: Theme.chamferLg
                        fillColor: Theme.chalkSurface
                        borderColor: Theme.chalkSurface
                        borderWidth: Theme.borderWidth
                        insetHairline: true
                        insetColor: Qt.rgba(Theme.inkOnChalk.r, Theme.inkOnChalk.g, Theme.inkOnChalk.b, 0.14)
                        cornerNotch: true
                        sparkColor: Theme.sparkAmber

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                if (root.clockCalendarService) {
                                    root.clockCalendarService.openApp("clock/alarms");
                                } else {
                                    root.calendarRequested();
                                }
                            }
                        }

                        Item {
                            anchors.fill: parent
                            anchors.leftMargin: 20
                            anchors.rightMargin: 20
                            anchors.topMargin: 16
                            anchors.bottomMargin: 16

                            Column {
                                anchors.top: parent.top
                                anchors.left: parent.left
                                spacing: 4

                                Text {
                                    id: clockKicker
                                    text: "SYS // LOCAL TIME"
                                    color: Qt.rgba(Theme.inkOnChalk.r, Theme.inkOnChalk.g, Theme.inkOnChalk.b, 0.68)
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(10)
                                    font.weight: Font.Bold
                                    font.letterSpacing: 0.8
                                }

                                Row {
                                    id: homeClockLiveStrip
                                    objectName: "homeClockLiveStrip"
                                    visible: !!(root.clockCalendarService && (root.clockCalendarService.nextAlarm || root.clockCalendarService.shortestActiveTimer || root.clockCalendarService.focusActive))
                                    spacing: 8

                                    Text {
                                        visible: !!(root.clockCalendarService && root.clockCalendarService.nextAlarm)
                                        text: (root.clockCalendarService && root.clockCalendarService.nextAlarm)
                                            ? ("󰀠 " + String(root.clockCalendarService.nextAlarm.time || ""))
                                            : ""
                                        color: (root.clockCalendarService && root.clockCalendarService.nextAlarm && (root.clockCalendarService.nextAlarm.within30m || root.clockCalendarService.nextAlarm.snoozed))
                                            ? "#7A4A12"
                                            : Qt.rgba(Theme.inkOnChalk.r, Theme.inkOnChalk.g, Theme.inkOnChalk.b, 0.78)
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.px(11)
                                        font.weight: Font.Bold
                                        font.features: ({ "tnum": 1 })
                                    }

                                    Text {
                                        visible: !!(root.clockCalendarService && root.clockCalendarService.shortestActiveTimer)
                                        text: (root.clockCalendarService && root.clockCalendarService.shortestActiveTimer)
                                            ? ("TMR " + ClockCal.formatMMSS(Number(root.clockCalendarService.shortestActiveTimer.remainingSec || 0) * 1000))
                                            : ""
                                        color: "#7A4A12"
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.px(11)
                                        font.weight: Font.Bold
                                        font.features: ({ "tnum": 1 })
                                    }

                                    Text {
                                        visible: !!(root.clockCalendarService && root.clockCalendarService.focusActive && !root.clockCalendarService.shortestActiveTimer)
                                        text: root.clockCalendarService
                                            ? ("FOCUS " + ClockCal.formatMMSS(Number(root.clockCalendarService.focusRemainingSec || 0) * 1000))
                                            : ""
                                        color: "#2E4635"
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.px(11)
                                        font.weight: Font.Bold
                                        font.features: ({ "tnum": 1 })
                                    }
                                }
                            }

                            Column {
                                id: clockLeftCol
                                anchors.left: parent.left
                                anchors.bottom: parent.bottom
                                width: Math.max(110, parent.width - clockRightCol.width - 14)
                                spacing: 4

                                Text {
                                    text: root.clockTime
                                    color: Theme.inkOnChalk
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(48)
                                    font.weight: Font.Bold
                                    font.features: ({ "tnum": 1 })
                                }

                                Text {
                                    width: parent.width
                                    text: root.clockDate
                                    color: Qt.rgba(Theme.inkOnChalk.r, Theme.inkOnChalk.g, Theme.inkOnChalk.b, 0.78)
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(12)
                                    font.weight: Font.DemiBold
                                    font.features: ({ "tnum": 1 })
                                    elide: Text.ElideRight
                                }
                            }

                            Column {
                                id: clockRightCol
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                width: Math.min(136, Math.floor(parent.width * 0.42))
                                spacing: 6

                                Text {
                                    visible: root.weatherSummary.length > 0
                                    anchors.right: parent.right
                                    width: parent.width
                                    horizontalAlignment: Text.AlignRight
                                    text: root.weatherSummary
                                    color: Qt.rgba(Theme.inkOnChalk.r, Theme.inkOnChalk.g, Theme.inkOnChalk.b, 0.78)
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(11)
                                    font.features: ({ "tnum": 1 })
                                    elide: Text.ElideRight
                                }

                                Row {
                                    anchors.right: parent.right
                                    spacing: 6

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.tailscaleConnected ? "◆" : "◇"
                                        color: Theme.inkOnChalk
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.px(10)
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.tailscaleConnected ? "TAILSCALE // ON" : "TAILSCALE // OFF"
                                        color: Qt.rgba(Theme.inkOnChalk.r, Theme.inkOnChalk.g, Theme.inkOnChalk.b, root.tailscaleConnected ? 0.92 : 0.72)
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.px(10)
                                        font.weight: Font.Bold
                                        font.letterSpacing: 0.8
                                    }
                                }

                                Row {
                                    anchors.right: parent.right
                                    spacing: 5
                                    visible: !!(root.powerService && root.powerService.hasBattery)

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.powerService ? root.powerService.batteryIcon : "󰁹"
                                        color: Theme.inkOnChalk
                                        font.family: Theme.fontMono
                                        font.pixelSize: 13
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.powerService ? (Math.round(root.powerService.percentage) + "%") : ""
                                        color: Theme.inkOnChalk
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.px(12)
                                        font.weight: Font.Bold
                                        font.features: ({ "tnum": 1 })
                                    }
                                }

                                Row {
                                    visible: !!(root.powerService && root.powerService.hasPeripheralBatteries)
                                    anchors.right: parent.right
                                    spacing: 4

                                    Repeater {
                                        model: (root.powerService && root.powerService.peripheralBatteries)
                                            ? ListUtil.toArray(root.powerService.peripheralBatteries).slice(0, 2)
                                            : []

                                        delegate: ChamferSurface {
                                            id: homePeriphChip
                                            required property var modelData
                                            width: homePeriphRow.implicitWidth + 10
                                            height: 20
                                            chamferSize: Theme.chamferSm
                                            chamferTL: false
                                            chamferBL: false
                                            chamferBR: false
                                            fillColor: homePeriphChip.modelData.low
                                                ? Theme.dangerFill
                                                : Theme.flintBase
                                            borderColor: homePeriphChip.modelData.low
                                                ? Theme.dangerOxide
                                                : Theme.hairlineOuter
                                            borderWidth: Theme.borderWidth

                                            Row {
                                                id: homePeriphRow
                                                anchors.centerIn: parent
                                                spacing: 3

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: String(homePeriphChip.modelData.iconText || "󰂯")
                                                    color: homePeriphChip.modelData.low ? Theme.dangerFg : Theme.chalkText
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 10
                                                }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: String(homePeriphChip.modelData.percentage) + "%"
                                                    color: homePeriphChip.modelData.low ? Theme.dangerFg : Theme.chalkText
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: Theme.px(10)
                                                    font.weight: Font.Bold
                                                    font.features: ({ "tnum": 1 })
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Calendar Agenda card (mineral Flint plate)
                    ChamferSurface {
                        visible: wSlot.modelData.id === "calendar"
                        anchors.fill: parent
                        chamferSize: Theme.chamferLg
                        fillColor: Theme.flintBase
                        borderColor: Theme.hairlineOuter
                        borderWidth: Theme.borderWidth
                        insetHairline: true

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                if (root.clockCalendarService) {
                                    root.clockCalendarService.openApp("calendar/month");
                                } else {
                                    root.calendarRequested();
                                }
                            }
                        }

                        Column {
                            anchors.fill: parent
                            anchors.margins: 18
                            spacing: 10

                            Item {
                                width: parent.width
                                height: 28

                                Text {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "ATTODAO // AGENDA"
                                    color: Theme.flintTextMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(10)
                                    font.weight: Font.Bold
                                    font.letterSpacing: 0.8
                                }

                                Row {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 8

                                    ChamferSurface {
                                        objectName: "homeCalendarQuickAddBtn"
                                        width: 28
                                        height: 28
                                        chamferTL: false
                                        chamferTR: true
                                        chamferBL: false
                                        chamferBR: false
                                        chamferSize: Theme.chamferSm
                                        fillColor: homeCalAddTap.pressed ? Theme.surfacePress : Theme.flintPlate
                                        borderColor: Theme.hairlineOuter
                                        borderWidth: Theme.borderWidth

                                        Text {
                                            anchors.centerIn: parent
                                            text: "+"
                                            color: Theme.sparkAmber
                                            font.family: Theme.fontMono
                                            font.pixelSize: Theme.px(15)
                                            font.weight: Font.Bold
                                        }

                                        TapHandler {
                                            id: homeCalAddTap
                                            gesturePolicy: TapHandler.ReleaseWithinBounds
                                            onTapped: {
                                                if (root.clockCalendarService) {
                                                    root.clockCalendarService.openApp("calendar/month?new=1");
                                                } else {
                                                    root.calendarRequested();
                                                }
                                            }
                                        }
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "󰃭"
                                        color: Theme.sparkAmber
                                        font.family: Theme.fontMono
                                        font.pixelSize: 14
                                    }
                                }
                            }

                            Column {
                                width: parent.width
                                spacing: 8

                                Repeater {
                                    model: ListUtil.toArray(root.effectiveCalendarEvents).slice(0, 3)

                                    delegate: Row {
                                        id: agRow
                                        required property int index
                                        required property var modelData
                                        width: parent.width
                                        spacing: 9

                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 3
                                            height: 14
                                            color: (agRow.modelData && agRow.modelData.color)
                                                ? String(agRow.modelData.color)
                                                : (agRow.index === 0 ? Theme.sparkAmber : Theme.hairlineOuter)
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 44
                                            text: String(agRow.modelData.time || "")
                                            color: Theme.flintTextMuted
                                            font.family: Theme.fontMono
                                            font.pixelSize: Theme.px(11)
                                            font.weight: Font.Bold
                                            font.features: ({ "tnum": 1 })
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: Math.max(40, parent.width - 62)
                                            text: String(agRow.modelData.title || "")
                                            color: Theme.chalkText
                                            font.family: Theme.fontSans
                                            font.pixelSize: Theme.px(13)
                                            elide: Text.ElideRight
                                        }
                                    }
                                }

                                Text {
                                    visible: ListUtil.toArray(root.effectiveCalendarEvents).length === 0
                                    text: "予定はありません"
                                    color: Theme.flintTextMuted
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(11)
                                }
                            }
                        }
                    }

                    // MPRIS Media Player card (vertical in landscape, compact horizontal spanning 2 cols in portrait)
                    ChamferSurface {
                        objectName: wSlot.modelData.id === "mpris" ? "homeMediaCard" : ""
                        visible: wSlot.modelData.id === "mpris"
                        anchors.fill: parent
                        chamferSize: Theme.chamferLg
                        fillColor: Theme.flintBase
                        borderColor: Theme.hairlineOuter
                        borderWidth: Theme.borderWidth
                        insetHairline: true

                        readonly property bool compact: !!wSlot.modelData.compactHorizontal

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.notificationsRequested()
                        }

                        // Compact horizontal portrait layout
                        Item {
                            visible: parent.compact
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16

                            Row {
                                anchors.left: parent.left
                                anchors.right: compactCtrls.left
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 12

                                RecessedWell {
                                    width: 48
                                    height: 48
                                    chamferTL: true
                                    chamferTR: true
                                    chamferBL: true
                                    chamferBR: true
                                    chamferSize: Theme.chamferSm
                                    fillColor: Theme.flintWell
                                    topBorderColor: Theme.hairlineOuter
                                    bottomBorderColor: Theme.wellCatchlight
                                    clip: true

                                    Image {
                                        anchors.fill: parent
                                        anchors.margins: 1
                                        source: (root.mprisService && root.mprisService.trackArtUrl) ? root.mprisService.trackArtUrl : ""
                                        fillMode: Image.PreserveAspectCrop
                                        visible: source.toString().length > 0
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        visible: !(root.mprisService && root.mprisService.trackArtUrl)
                                        text: "󰎈"
                                        color: Theme.sparkAmber
                                        font.family: Theme.fontMono
                                        font.pixelSize: 20
                                    }
                                }

                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(60, parent.width - 60)
                                    spacing: 3

                                    Text {
                                        width: parent.width
                                        text: (root.mprisService && root.mprisService.hasPlayer)
                                            ? (root.mprisService.trackTitle || "再生中")
                                            : "メディア"
                                        color: Theme.chalkText
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(14)
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        width: parent.width
                                        text: (root.mprisService && root.mprisService.hasPlayer)
                                            ? (root.mprisService.trackArtist || root.mprisService.trackAlbum || "")
                                            : "再生なし"
                                        color: Theme.flintTextMuted
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(11)
                                        elide: Text.ElideRight
                                    }

                                    Rectangle {
                                        width: parent.width
                                        height: 2
                                        color: Theme.flintWell

                                        Rectangle {
                                            width: parent.width * root.mprisProgress
                                            height: parent.height
                                            color: Theme.sparkAmber
                                        }
                                    }
                                }
                            }

                            Row {
                                id: compactCtrls
                                objectName: wSlot.modelData.id === "mpris" ? "homeMediaCompactControls" : ""
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6

                                IconButton {
                                    iconText: "󰒮"
                                    variant: "tonal"
                                    buttonSize: 40
                                    accessibleLabel: "Previous track"
                                    onClicked: { if (root.mprisService) root.mprisService.previous(); }
                                }

                                IconButton {
                                    iconText: (root.mprisService && root.mprisService.isPlaying) ? "󰏤" : "󰐊"
                                    variant: "accent"
                                    buttonSize: 40
                                    accessibleLabel: "Play or pause"
                                    onClicked: { if (root.mprisService) root.mprisService.togglePlaying(); }
                                }

                                IconButton {
                                    iconText: "󰒭"
                                    variant: "tonal"
                                    buttonSize: 40
                                    accessibleLabel: "Next track"
                                    onClicked: { if (root.mprisService) root.mprisService.next(); }
                                }
                            }
                        }

                        // Standard landscape vertical layout
                        Column {
                            visible: !parent.compact
                            anchors.fill: parent
                            anchors.leftMargin: 18
                            anchors.rightMargin: 18
                            anchors.topMargin: 16
                            anchors.bottomMargin: 18
                            spacing: 6

                            Item {
                                width: parent.width
                                height: 14

                                Text {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: ((root.mprisService && root.mprisService.activePlayer && root.mprisService.activePlayer.identity)
                                        ? String(root.mprisService.activePlayer.identity)
                                        : "MEDIA").toUpperCase()
                                    color: Theme.flintTextMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(10)
                                    font.weight: Font.Bold
                                    font.letterSpacing: 0.8
                                }

                                Text {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰎈"
                                    color: Theme.sparkAmber
                                    font.family: Theme.fontMono
                                    font.pixelSize: 14
                                }
                            }

                            Row {
                                width: parent.width
                                spacing: 12

                                RecessedWell {
                                    width: 40
                                    height: 40
                                    chamferTL: true
                                    chamferTR: true
                                    chamferBL: true
                                    chamferBR: true
                                    chamferSize: Theme.chamferSm
                                    fillColor: Theme.flintWell
                                    topBorderColor: Theme.hairlineOuter
                                    bottomBorderColor: Theme.wellCatchlight
                                    clip: true

                                    Image {
                                        anchors.fill: parent
                                        anchors.margins: 1
                                        source: (root.mprisService && root.mprisService.trackArtUrl) ? root.mprisService.trackArtUrl : ""
                                        fillMode: Image.PreserveAspectCrop
                                        visible: source.toString().length > 0
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        visible: !(root.mprisService && root.mprisService.trackArtUrl)
                                        text: "󰎈"
                                        color: Theme.sparkAmber
                                        font.family: Theme.fontMono
                                        font.pixelSize: 18
                                    }
                                }

                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(60, parent.width - 52)
                                    spacing: 2

                                    Text {
                                        width: parent.width
                                        text: (root.mprisService && root.mprisService.hasPlayer)
                                            ? (root.mprisService.trackTitle || "Now Playing")
                                            : "Not playing"
                                        color: Theme.chalkText
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(14)
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        width: parent.width
                                        text: (root.mprisService && root.mprisService.hasPlayer)
                                            ? (root.mprisService.trackArtist || root.mprisService.trackAlbum || "")
                                            : ""
                                        color: Theme.flintTextMuted
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.px(11)
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            Rectangle {
                                width: parent.width
                                height: 2
                                color: Theme.flintWell

                                Rectangle {
                                    width: parent.width * root.mprisProgress
                                    height: parent.height
                                    color: Theme.sparkAmber
                                }
                            }

                            Row {
                                objectName: wSlot.modelData.id === "mpris" ? "homeMediaControls" : ""
                                spacing: 6

                                IconButton {
                                    iconText: "󰒮"
                                    variant: "tonal"
                                    buttonSize: Profile.isTablet ? 40 : 32
                                    accessibleLabel: "Previous track"
                                    onClicked: { if (root.mprisService) root.mprisService.previous(); }
                                }

                                IconButton {
                                    iconText: (root.mprisService && root.mprisService.isPlaying) ? "󰏤" : "󰐊"
                                    variant: "accent"
                                    buttonSize: Profile.isTablet ? 40 : 32
                                    accessibleLabel: "Play or pause"
                                    onClicked: { if (root.mprisService) root.mprisService.togglePlaying(); }
                                }

                                IconButton {
                                    iconText: "󰒭"
                                    variant: "tonal"
                                    buttonSize: Profile.isTablet ? 40 : 32
                                    accessibleLabel: "Next track"
                                    onClicked: { if (root.mprisService) root.mprisService.next(); }
                                }
                            }
                        }
                    }

                    // Optional AttOS Jobs widget (mineral plate + sparkAmber status sparkline)
                    ChamferSurface {
                        visible: wSlot.modelData.id === "attos-jobs"
                        anchors.fill: parent
                        chamferSize: Theme.chamferLg
                        fillColor: Theme.flintBase
                        borderColor: Theme.hairlineOuter
                        borderWidth: Theme.borderWidth
                        insetHairline: true

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.attosJobsRequested()
                        }

                        Column {
                            anchors.fill: parent
                            anchors.margins: 18
                            spacing: 8

                            Row {
                                width: parent.width
                                spacing: 8

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 6
                                    height: 6
                                    color: root.attosJobsRunning > 0 ? Theme.sparkAmber : Theme.flintTextMuted
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "ATTOS-JOBS"
                                    color: Theme.flintTextMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(10)
                                    font.weight: Font.Bold
                                    font.letterSpacing: 0.8
                                }
                            }

                            Text {
                                text: root.attosJobsRunning > 0
                                    ? (root.attosJobsRunning + " ACTIVE")
                                    : "IDLE"
                                color: Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(18)
                                font.weight: Font.Bold
                                font.features: ({ "tnum": 1 })
                            }

                            RecessedWell {
                                visible: root.jobsSparkPoints.length >= 2
                                width: parent.width
                                height: 22
                                fillColor: Theme.flintWell

                                Shape {
                                    id: jobsSparkShape
                                    anchors.fill: parent
                                    anchors.margins: 3

                                    ShapePath {
                                        fillColor: "transparent"
                                        strokeWidth: 2
                                        strokeColor: root.attosJobsRunning > 0 ? Theme.sparkAmber : Theme.sparkDim
                                        joinStyle: ShapePath.MiterJoin

                                        PathSvg {
                                            path: ChamferGeometry.pointsToSvgPath(
                                                ChamferGeometry.sparklinePoints(
                                                    root.jobsSparkPoints,
                                                    Math.max(10, jobsSparkShape.width),
                                                    Math.max(6, jobsSparkShape.height),
                                                    12
                                                ),
                                                false
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ==================== REAL FOLDER TABS + SEMI-TRANSPARENT A->Z DRAWER ====================
        Item {
            id: drawerSection
            objectName: "homeDrawerSection"
            anchors.top: widgetArea.bottom
            anchors.topMargin: root.metrics.sectionGap
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            z: 4

            // Folder Tab Strip (active tab sits flush at y = tabStrip.height with openBottom: true)
            Item {
                id: tabStrip
                objectName: "homeDrawerTabStrip"
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: root.drawerTabMetrics.activeH
                z: 2

                Flickable {
                    id: tabFlick
                    objectName: "homeDrawerTabFlick"
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: sortBadge.visible ? sortBadge.left : parent.right
                    anchors.rightMargin: sortBadge.visible ? 10 : 0
                    contentWidth: tabRow.implicitWidth
                    contentHeight: height
                    flickableDirection: Flickable.HorizontalFlick
                    boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds
                    boundsMovement: Flickable.FollowBoundsBehavior
                    flickDeceleration: Theme.flickDeceleration
                    maximumFlickVelocity: Theme.flickMaxVelocity
                    clip: true
                    interactive: contentWidth > width

                    rebound: Transition {
                        NumberAnimation {
                            properties: "x,y"
                            duration: Theme.elasticReboundMs
                            easing.type: Easing.OutQuint
                        }
                    }

                    onContentXChanged: root._updateActiveTabGap()
                    onWidthChanged: root._updateActiveTabGap()

                    Row {
                        id: tabRow
                        anchors.bottom: parent.bottom
                        height: parent.height
                        spacing: root.drawerTabMetrics.gap

                        onWidthChanged: root._updateActiveTabGap()

                        Repeater {
                            id: tabRepeater
                            model: root.drawerTabs

                            delegate: Item {
                                id: tabBtn
                                required property var modelData
                                required property int index

                                readonly property string tabId: String(tabBtn.modelData.id)
                                readonly property bool isActive: tabId === root.activeTab
                                readonly property int tabCount: {
                                    const c = root.tabCounts[tabId];
                                    return (typeof c === "number") ? c : 0;
                                }

                                objectName: "homeDrawerTab_" + tabId
                                anchors.bottom: parent.bottom
                                width: Math.max(
                                    root.drawerTabMetrics.minW,
                                    tabInnerRow.implicitWidth + root.drawerTabMetrics.padH * 2
                                )
                                height: Math.max(Profile.isTablet ? 44 : 0, isActive ? root.drawerTabMetrics.activeH : root.drawerTabMetrics.idleH)

                                onXChanged: if (isActive) Qt.callLater(root._updateActiveTabGap)
                                onWidthChanged: if (isActive) Qt.callLater(root._updateActiveTabGap)

                                ChamferSurface {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: tabBtn.isActive ? root.drawerTabMetrics.activeH : root.drawerTabMetrics.idleH
                                    chamferTL: true
                                    chamferTR: true
                                    chamferBL: false
                                    chamferBR: false
                                    chamferSize: Theme.chamferSm
                                    fillColor: tabBtn.isActive ? Theme.drawerFill : Theme.tabIdleFill
                                    borderColor: tabBtn.isActive ? Theme.hairlineOuter : Theme.hairlineInner
                                    borderWidth: Theme.borderWidth
                                    openBottom: true
                                    topSparkActive: tabBtn.isActive
                                    sparkColor: Theme.sparkAmber
                                }

                                Row {
                                    id: tabInnerRow
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: Math.round(((tabBtn.isActive ? root.drawerTabMetrics.activeH : root.drawerTabMetrics.idleH) - height) / 2) + (tabBtn.isActive ? 1 : 0)
                                    spacing: 8

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: String(tabBtn.modelData.label)
                                        color: tabBtn.isActive
                                            ? Theme.chalkText
                                            : Qt.rgba(Theme.chalkText.r, Theme.chalkText.g, Theme.chalkText.b, 0.84)
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.px(Math.round(root.drawerTabMetrics.fontPx))
                                        font.weight: tabBtn.isActive ? Font.Bold : Font.DemiBold
                                        font.letterSpacing: 0.8
                                    }

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Math.max(20, tabCountText.implicitWidth + 10)
                                        height: Theme.px(Math.round(root.drawerTabMetrics.countPx)) + 6
                                        color: tabBtn.isActive ? Theme.chalkSurface : Theme.flintWell
                                        border.width: tabBtn.isActive ? 0 : Theme.borderWidth
                                        border.color: Theme.hairlineInner

                                        Text {
                                            id: tabCountText
                                            anchors.centerIn: parent
                                            text: String(tabBtn.tabCount)
                                            color: tabBtn.isActive ? Theme.inkOnChalk : Theme.flintTextMuted
                                            font.family: Theme.fontMono
                                            font.pixelSize: Theme.px(Math.round(root.drawerTabMetrics.countPx))
                                            font.weight: Font.Bold
                                            font.features: ({ "tnum": 1 })
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: root.setActiveTab(tabBtn.tabId)
                                }
                            }
                        }
                    }
                }

                // Right-aligned A->Z sort readout (hidden on compact portrait widths so tabs keep space).
                ChamferSurface {
                    id: sortBadge
                    visible: !root.isPortrait && parent.width >= 760
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 6
                    width: sortBadgeRow.implicitWidth + 18
                    height: Profile.isTablet ? 30 : 24
                    chamferSize: Theme.chamferSm
                    fillColor: Theme.flintWell
                    borderColor: Theme.hairlineOuter
                    borderWidth: Theme.borderWidth

                    Row {
                        id: sortBadgeRow
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "A→Z"
                            color: Theme.sparkAmber
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(10)
                            font.weight: Font.Bold
                            font.letterSpacing: 0.8
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "// " + root.drawerApps.length
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(10)
                            font.weight: Font.Bold
                            font.features: ({ "tnum": 1 })
                        }
                    }
                }
            }

            // Physically joined semi-transparent drawer body (0px overlap -> zero double-blending seam, zero blur).
            Item {
                id: drawerBody
                objectName: "homeDrawerBody"
                anchors.top: tabStrip.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                z: 1

                ChamferSurface {
                    id: drawerFrame
                    objectName: "homeDrawerFrame"
                    anchors.fill: parent
                    chamferTL: !root._drawerHasGap || root._tabGapStart > Theme.chamferLg
                    chamferTR: !root._drawerHasGap || root._tabGapEnd < width - Theme.chamferLg
                    chamferBL: true
                    chamferBR: true
                    chamferSize: Theme.chamferLg
                    fillColor: Theme.drawerFill
                    borderColor: Theme.hairlineOuter
                    borderWidth: Theme.borderWidth
                    insetHairline: false
                    topGapStart: root._tabGapStart
                    topGapEnd: root._tabGapEnd

                    onWidthChanged: Qt.callLater(root._updateActiveTabGap)
                }

                // Looping horizontal swipe anywhere on the drawer body (coexists with vertical GridView scroll).
                DragHandler {
                    id: drawerSwipeDrag
                    objectName: "homeDrawerSwipeDrag"
                    target: null
                    enabled: root.isHomeVisible && root.activeFolder === null && root.quickActionApp === null
                    xAxis.enabled: true
                    yAxis.enabled: false
                    dragThreshold: 14
                    acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Mouse | PointerDevice.Stylus

                    onActiveChanged: {
                        if (active) {
                            root._swipeStartX = centroid.pressPosition.x;
                            root._swipeStartY = centroid.pressPosition.y;
                            root._swipeFired = false;
                        } else {
                            if (!root._swipeFired) {
                                root.handleDrawerSwipe(
                                    centroid.position.x - root._swipeStartX,
                                    centroid.position.y - root._swipeStartY
                                );
                            }
                            root._swipeFired = false;
                        }
                    }

                    onActiveTranslationChanged: {
                        if (!active || root._swipeFired) return;
                        root.handleDrawerSwipe(
                            centroid.position.x - root._swipeStartX,
                            centroid.position.y - root._swipeStartY
                        );
                    }
                }

                // In-progress banner while Droidloom async uninstall runs.
                ChamferSurface {
                    id: uninstallingBanner
                    objectName: "homeUninstallingBanner"
                    visible: root.uninstallingAppName.length > 0
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.topMargin: 12
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    height: Math.max(Profile.minTouchTarget, uninstallingBannerText.implicitHeight + 16)
                    chamferSize: Theme.chamferSm
                    fillColor: Theme.flintBase
                    borderColor: Theme.sparkAmber
                    borderWidth: Theme.borderWidth
                    z: 5

                    Text {
                        id: uninstallingBannerText
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        text: root.uninstallingAppName + " をアンインストール中..."
                        color: Theme.sparkAmber
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(12)
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                }

                // Concise error banner when Droidloom uninstall fails.
                ChamferSurface {
                    id: uninstallBanner
                    objectName: "homeUninstallErrorBanner"
                    visible: root.uninstallBannerText.length > 0
                    anchors.top: uninstallingBanner.visible ? uninstallingBanner.bottom : parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.topMargin: uninstallingBanner.visible ? 8 : 12
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    height: Math.max(Profile.minTouchTarget, uninstallBannerRow.implicitHeight + 16)
                    chamferSize: Theme.chamferSm
                    fillColor: Theme.dangerFill
                    borderColor: Theme.dangerOxide
                    borderWidth: Theme.borderWidth
                    z: 5

                    Row {
                        id: uninstallBannerRow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 12
                        anchors.rightMargin: 8
                        spacing: 10

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(80, parent.width - uninstallDismissBtn.width - 10)
                            text: root.uninstallBannerText
                            color: Theme.dangerFg
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(11)
                            font.weight: Font.DemiBold
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }

                        IconButton {
                            id: uninstallDismissBtn
                            anchors.verticalCenter: parent.verticalCenter
                            iconText: "󰅖"
                            variant: "ghost"
                            buttonSize: 28
                            accessibleLabel: "アンインストールエラーを閉じる"
                            onClicked: root.dismissUninstallError()
                        }
                    }
                }

                Item {
                    id: drawerGridWrap
                    anchors.top: uninstallBanner.visible
                        ? uninstallBanner.bottom
                        : (uninstallingBanner.visible ? uninstallingBanner.bottom : parent.top)
                    anchors.topMargin: (uninstallBanner.visible || uninstallingBanner.visible) ? 8 : 16
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 12
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.right: scrollRail.left
                    anchors.rightMargin: 10
                    clip: true

                    GridView {
                        id: drawerGrid
                        objectName: "homeDrawerGrid"
                        anchors.fill: parent
                        transform: Translate { x: root._tabSlideOffset }
                        model: root.drawerApps
                        cellWidth: Math.max(76, Math.floor(width / root.drawerColumns))
                        cellHeight: root.metrics.appRowHeight
                        boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds
                        boundsMovement: Flickable.FollowBoundsBehavior
                        flickableDirection: Flickable.VerticalFlick
                        flickDeceleration: Theme.flickDeceleration
                        maximumFlickVelocity: Theme.flickMaxVelocity
                        interactive: root.isHomeVisible && root.activeFolder === null && root.quickActionApp === null
                        clip: true

                        rebound: Transition {
                            NumberAnimation {
                                properties: "x,y"
                                duration: Theme.elasticReboundMs
                                easing.type: Easing.OutQuint
                            }
                        }

                        // Pull-to-Spotlight when overscrolling past contentY <= 0.
                        onContentYChanged: {
                            if (dragging && contentY <= -HomeLayoutModel.SPOTLIGHT_PULL_MIN_DY) {
                                root._checkSpotlightPull(0, -contentY);
                            }
                        }

                        onDraggingChanged: {
                            if (!dragging) {
                                root._spotlightFired = false;
                            }
                        }

                        delegate: Item {
                            id: tile
                            required property var modelData
                            required property int index

                            width: drawerGrid.cellWidth
                            height: drawerGrid.cellHeight

                            readonly property bool isHighlighted: root.quickActionApp !== null
                                && String(root.quickActionApp.id || "") === String(tile.modelData.id || "")
                            readonly property bool isKeyboardFocused: root.activeFolder === null
                                && root.quickActionApp === null
                                && tile.index === root.selectedAppIndex

                            Rectangle {
                                visible: tile.isKeyboardFocused
                                anchors.fill: parent
                                anchors.margins: 2
                                color: "transparent"
                                border.width: 2
                                border.color: Theme.focusRing
                            }

                            Column {
                                anchors.centerIn: parent
                                spacing: 8
                                opacity: tile.isHighlighted ? 0.0 : 1.0
                                scale: tileMouse.pressed ? 0.90 : 1.0

                                Behavior on scale {
                                    NumberAnimation {
                                        duration: Theme.snapFastMs
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                // Colored app icon inside Architectural Mineral chamfered frame.
                                AppIcon {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    appId: String(tile.modelData.id || "")
                                    label: String(tile.modelData.name || "")
                                    iconSource: String(tile.modelData.iconSource || "")
                                    iconSize: Profile.isTablet ? 64 : 56
                                    isAndroid: root.showAndroidBadge && !!tile.modelData.isAndroid
                                    badgeCount: root.notificationService
                                        ? root.notificationService.badgeCountFor(String(tile.modelData.id || ""))
                                        : 0
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: Math.max(68, tile.width - 10)
                                    horizontalAlignment: Text.AlignHCenter
                                    text: String(tile.modelData.name || tile.modelData.id || "")
                                    color: Theme.chalkText
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(12)
                                    font.weight: Font.Medium
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                id: tileMouse
                                anchors.fill: parent
                                pressAndHoldInterval: 420
                                property bool _held: false
                                onPressed: _held = false
                                onPressAndHold: {
                                    _held = true;
                                    const pos = tile.mapToItem(root, 0, 0);
                                    root.openQuickActions(tile.modelData, {
                                        x: pos.x,
                                        y: pos.y,
                                        width: tile.width,
                                        height: tile.height
                                    });
                                }
                                onClicked: {
                                    if (_held) {
                                        _held = false;
                                        return;
                                    }
                                    root._launch(tile.modelData);
                                }
                            }
                        }
                    }

                    ChamferSurface {
                        visible: root.drawerApps.length === 0
                        anchors.centerIn: parent
                        width: emptyCol.implicitWidth + 36
                        height: emptyCol.implicitHeight + 28
                        chamferSize: Theme.chamferMd
                        fillColor: Theme.flintBase
                        borderColor: Theme.hairlineOuter
                        borderWidth: Theme.borderWidth

                        Column {
                            id: emptyCol
                            anchors.centerIn: parent
                            spacing: 10

                            Text {
                                objectName: "homeDrawerEmptyLabel"
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root.activeTab + " にアプリがありません"
                                color: Theme.chalkText
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(12)
                                font.weight: Font.Bold
                            }

                            InlayBadge {
                                objectName: "homeDrawerShowAllBtn"
                                visible: root.activeTab !== "ALL"
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "すべてのアプリを表示"
                                uppercase: false
                                clickable: true
                                onClicked: root.setActiveTab("ALL")
                            }
                        }
                    }
                }

                // Thin right-edge mineral scroll rail with sparkAmber-topped thumb.
                Rectangle {
                    id: scrollRail
                    objectName: "homeDrawerScrollRail"
                    anchors.top: drawerGridWrap.top
                    anchors.bottom: drawerGridWrap.bottom
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    width: 6
                    color: Theme.flintWell
                    border.width: Theme.borderWidth
                    border.color: Theme.hairlineInner
                    opacity: drawerGrid.contentHeight > drawerGrid.height + 1 ? 1.0 : 0.35

                    Rectangle {
                        id: scrollThumb
                        objectName: "homeDrawerScrollThumb"
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 1
                        anchors.rightMargin: 1
                        readonly property real availH: Math.max(0, parent.height - 2)
                        readonly property real rawRatio: drawerGrid.visibleArea.heightRatio
                        readonly property real thumbH: Math.max(20, Math.min(availH, availH * (rawRatio > 0 && rawRatio <= 1 ? rawRatio : 1)))
                        readonly property real maxTravel: Math.max(0, availH - thumbH)
                        readonly property real scrollFrac: {
                            const span = Math.max(0, drawerGrid.contentHeight - drawerGrid.height);
                            if (span <= 0) return 0;
                            return Math.max(0, Math.min(1, drawerGrid.contentY / span));
                        }
                        y: 1 + maxTravel * scrollFrac
                        height: thumbH
                        color: Theme.chalkSurface

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: Theme.sparkLineWidth
                            color: Theme.sparkAmber
                        }
                    }
                }
            }
        }
    }

    // ==================== FOLDER POPUP OVERLAY (COMPAT) ====================
    PopupScrim {
        anchors.fill: parent
        z: 10
        active: root.isHomeVisible && root.activeFolder !== null
        onDismissed: root.closeFolder()
    }

    ChamferSurface {
        id: folderPopup
        objectName: "homeFolderPopup"
        z: 25
        opacity: (root.isHomeVisible && root.activeFolder !== null) ? 1.0 : 0.0
        visible: opacity > 0.01
        enabled: root.isHomeVisible && root.activeFolder !== null
        anchors.centerIn: parent
        width: Math.min(parent.width - 48, 360)
        height: Math.min(parent.height - 80, folderCol.implicitHeight + 40)
        chamferSize: Theme.chamferLg
        fillColor: Theme.flintBase
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true
        topSparkActive: true

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.panelTransitionMs
                easing.type: Easing.OutQuart
            }
        }

        Column {
            id: folderCol
            anchors.fill: parent
            anchors.margins: 20
            spacing: 14

            Item {
                width: parent.width
                height: Math.max(Profile.minTouchTarget, 36)

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.activeFolder ? String(root.activeFolder.name || "Folder") : ""
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(14)
                    font.weight: Font.Bold
                    font.letterSpacing: 0.8
                }

                IconButton {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    iconText: "󰅖"
                    variant: "tonal"
                    buttonSize: 36
                    accessibleLabel: "Close folder"
                    onClicked: root.closeFolder()
                }
            }

            Flickable {
                width: parent.width
                height: Math.min(folderGrid.implicitHeight, Math.max(120, root.height - 200))
                contentWidth: width
                contentHeight: folderGrid.implicitHeight
                clip: true
                boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds

                Grid {
                    id: folderGrid
                    width: parent.width
                columns: root.activeFolder ? Math.max(2, root.activeFolder.columns) : 3
                columnSpacing: 16
                rowSpacing: 14

                Repeater {
                    model: root.activeFolder ? ListUtil.toArray(root.activeFolder.apps) : []
                    delegate: Item {
                        id: fTile
                        required property var modelData
                        width: 92
                        height: 92

                        Column {
                            anchors.centerIn: parent
                            spacing: 6

                            AppIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                appId: String(fTile.modelData.id || "")
                                label: String(fTile.modelData.name || "")
                                iconSource: String(fTile.modelData.iconSource || "")
                                iconSize: 54
                                isAndroid: root.showAndroidBadge && !!fTile.modelData.isAndroid
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 88
                                horizontalAlignment: Text.AlignHCenter
                                text: String(fTile.modelData.name || "")
                                color: Theme.chalkText
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(12)
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root._launch(fTile.modelData)
                        }
                    }
                }
            }
            }
        }
    }

    // ==================== IPADOS LONG-PRESS CONTEXT MENU (TILE ABOVE SCRIM) ====================
    PopupScrim {
        id: quickActionScrim
        objectName: "homeQuickActionScrim"
        anchors.fill: parent
        z: 10
        active: root.isHomeVisible && root.quickActionApp !== null
        onDismissed: root.closeQuickActions()
    }

    // Highlighted tile cloned directly under root at z: 20 so it escapes drawerGrid clip & sits above scrim.
    ChamferSurface {
        id: quickActionHighlightTile
        objectName: "homeQuickActionHighlightTile"
        z: 20
        readonly property bool hasAnchor: root._quickActionAnchorRect !== null
        readonly property real tileW: hasAnchor ? root._quickActionAnchorRect.width : 116
        readonly property real tileH: hasAnchor ? root._quickActionAnchorRect.height : 112
        x: hasAnchor
            ? Math.max(8, Math.min(root.width - tileW - 8, root._quickActionAnchorRect.x))
            : Math.round((root.width - tileW) * 0.5)
        y: hasAnchor
            ? Math.max(8, Math.min(root.height - tileH - 8, root._quickActionAnchorRect.y))
            : Math.max(24, quickActionPopup.y - tileH - 12)
        width: tileW
        height: tileH
        opacity: (root.isHomeVisible && root.quickActionApp !== null) ? 1.0 : 0.0
        visible: opacity > 0.01
        scale: (root.isHomeVisible && root.quickActionApp !== null) ? 1.04 : 0.96
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintPlate
        borderColor: Theme.sparkAmber
        borderWidth: Theme.borderWidth
        topSparkActive: true
        sparkColor: Theme.sparkAmber

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.snapFastMs
                easing.type: Easing.OutCubic
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: Theme.snapFastMs
                easing.type: Easing.OutCubic
            }
        }

        Column {
            anchors.centerIn: parent
            spacing: 8

            AppIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                appId: root.quickActionApp ? String(root.quickActionApp.id || "") : ""
                label: root.quickActionApp ? String(root.quickActionApp.name || "") : ""
                iconSource: root.quickActionApp ? String(root.quickActionApp.iconSource || "") : ""
                iconSize: Profile.isTablet ? 64 : 56
                badgeCount: 0
                isAndroid: root.showAndroidBadge && !!(root.quickActionApp && root.quickActionApp.isAndroid)
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.max(68, quickActionHighlightTile.width - 12)
                horizontalAlignment: Text.AlignHCenter
                text: root.quickActionApp ? String(root.quickActionApp.name || root.quickActionApp.id || "") : ""
                color: Theme.chalkText
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(12)
                font.weight: Font.DemiBold
                maximumLineCount: 1
                elide: Text.ElideRight
            }
        }
    }

    // Floating mineral context menu popover at z: 30 (above scrim & highlighted tile).
    ChamferSurface {
        id: quickActionPopup
        objectName: "homeQuickActionPopup"
        z: 30
        opacity: (root.isHomeVisible && root.quickActionApp !== null) ? 1.0 : 0.0
        visible: opacity > 0.01
        enabled: root.isHomeVisible && root.quickActionApp !== null
        width: Math.min(parent.width - 32, Profile.isTablet ? 276 : 252)
        height: quickActionCol.implicitHeight + 16
        x: {
            if (!root._quickActionAnchorRect) {
                return Math.round((parent.width - width) * 0.5);
            }
            const centerX = root._quickActionAnchorRect.x + root._quickActionAnchorRect.width * 0.5;
            const preferred = centerX - width * 0.5;
            return Math.max(16, Math.min(parent.width - width - 16, preferred));
        }
        y: {
            if (!root._quickActionAnchorRect) {
                return Math.round((parent.height - height) * 0.5);
            }
            const belowY = root._quickActionAnchorRect.y + root._quickActionAnchorRect.height + 10;
            if (belowY + height <= parent.height - 16) {
                return belowY;
            }
            const aboveY = root._quickActionAnchorRect.y - height - 10;
            if (aboveY >= 16) {
                return aboveY;
            }
            return Math.max(16, Math.min(parent.height - height - 16, Math.round((parent.height - height) * 0.5)));
        }
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintBase
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true
        topSparkActive: true
        sparkColor: Theme.sparkAmber

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.panelTransitionMs
                easing.type: Easing.OutQuart
            }
        }

        Column {
            id: quickActionCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 8
            spacing: 4

            // Header
            Row {
                width: parent.width
                height: 36
                spacing: 8

                AppIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    appId: root.quickActionApp ? String(root.quickActionApp.id || "") : ""
                    label: root.quickActionApp ? String(root.quickActionApp.name || "") : ""
                    iconSource: root.quickActionApp ? String(root.quickActionApp.iconSource || "") : ""
                    iconSize: 26
                    badgeCount: 0
                    isAndroid: false
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(40, parent.width - 96)
                    text: root.quickActionApp ? String(root.quickActionApp.name || root.quickActionApp.id || "") : ""
                    color: Theme.chalkText
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(13)
                    font.weight: Font.Bold
                    maximumLineCount: 1
                    elide: Text.ElideRight
                }

                InlayBadge {
                    anchors.verticalCenter: parent.verticalCenter
                    text: (root.quickActionApp && root.quickActionApp.isAndroid) ? "ANDROID" : "LINUX"
                    active: !!(root.quickActionApp && root.quickActionApp.isAndroid)
                    showCornerNotch: false
                    fontPixelSize: Theme.px(9)
                    horizontalPadding: 5
                    verticalPadding: 2
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.hairlineInner
            }

            // Standard menu actions
            Column {
                visible: !root.confirmingUninstall
                width: parent.width
                spacing: 2

                Repeater {
                    model: root.contextMenuItems

                    delegate: Column {
                        id: ctxEntry
                        required property var modelData
                        width: parent.width
                        spacing: 2

                        Rectangle {
                            visible: ctxEntry.modelData.action === "toggle-pin" || ctxEntry.modelData.action === "uninstall"
                            width: parent.width
                            height: 1
                            color: Theme.hairlineInner
                        }

                        ChamferSurface {
                            objectName: "homeQuickActionItem_" + String(ctxEntry.modelData.action || "")
                            width: parent.width
                            height: Profile.isTablet ? 44 : 36
                            chamferSize: Theme.chamferSm
                            chamferTL: false
                            chamferBL: false
                            chamferBR: false
                            fillColor: ctxMouse.pressed
                                ? (ctxEntry.modelData.danger ? Theme.dangerBg : Theme.surfacePress)
                                : (ctxMouse.containsMouse
                                    ? (ctxEntry.modelData.danger ? Theme.dangerBg : Theme.flintPlate)
                                    : "transparent")
                            borderColor: "transparent"
                            borderWidth: 0

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 10

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 18
                                    horizontalAlignment: Text.AlignHCenter
                                    text: String(ctxEntry.modelData.icon || "")
                                    color: ctxEntry.modelData.danger ? Theme.dangerOxide : Theme.chalkText
                                    font.family: Theme.fontMono
                                    font.pixelSize: 15
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(60, parent.width - 28)
                                    text: String(ctxEntry.modelData.label || "")
                                    color: ctxEntry.modelData.danger ? Theme.dangerOxide : Theme.chalkText
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(13)
                                    font.weight: ctxEntry.modelData.danger ? Font.DemiBold : Font.Medium
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                id: ctxMouse
                                anchors.fill: parent
                                hoverEnabled: !Profile.isTablet
                                onClicked: root._launchQuickAction(String(ctxEntry.modelData.action || ""))
                            }
                        }
                    }
                }
            }

            // Two-step inline confirmation for Droidloom uninstall
            Column {
                id: uninstallConfirmBox
                objectName: "homeUninstallConfirm"
                visible: root.confirmingUninstall
                width: parent.width
                spacing: 10

                Text {
                    width: parent.width
                    text: (root.quickActionApp ? String(root.quickActionApp.name || root.quickActionApp.id || "") : "")
                        + " をアンインストールしますか？"
                    color: Theme.chalkText
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(13)
                    font.weight: Font.Medium
                    wrapMode: Text.Wrap
                }

                Row {
                    width: parent.width
                    spacing: 8

                    ChamferSurface {
                        objectName: "homeUninstallCancelBtn"
                        width: Math.floor((parent.width - 8) * 0.44)
                        height: Profile.isTablet ? 44 : 36
                        chamferSize: Theme.chamferSm
                        fillColor: cancelMouse.pressed ? Theme.surfacePress : Theme.flintPlate
                        borderColor: Theme.hairlineOuter
                        borderWidth: Theme.borderWidth

                        Text {
                            anchors.centerIn: parent
                            text: "キャンセル"
                            color: Theme.chalkText
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(12)
                            font.weight: Font.DemiBold
                        }

                        MouseArea {
                            id: cancelMouse
                            anchors.fill: parent
                            onClicked: root.confirmingUninstall = false
                        }
                    }

                    ChamferSurface {
                        objectName: "homeUninstallExecuteBtn"
                        width: parent.width - Math.floor((parent.width - 8) * 0.44) - 8
                        height: Profile.isTablet ? 44 : 36
                        chamferSize: Theme.chamferSm
                        fillColor: execMouse.pressed
                            ? Qt.rgba(Theme.dangerOxide.r, Theme.dangerOxide.g, Theme.dangerOxide.b, 0.34)
                            : Theme.dangerBg
                        borderColor: Theme.dangerOxide
                        borderWidth: Theme.borderWidth

                        Text {
                            anchors.centerIn: parent
                            text: "アンインストール実行"
                            color: Theme.dangerOxide
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(12)
                            font.weight: Font.Bold
                        }

                        MouseArea {
                            id: execMouse
                            anchors.fill: parent
                            onClicked: root._executeUninstall()
                        }
                    }
                }
            }
        }
    }
}
