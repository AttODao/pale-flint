pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Wayland
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/RecentsLayoutModel.js" as RecentsLayoutModel
import "../compositor"
import "../components"

// Inner content of RecentsOverview, decoupled from PanelWindow/WlrLayershell so
// qmltestrunner can interactively verify grid layout, swipe-up physics, slow-app
// dismissal, and overlay transitions.
Item {
    id: root

    property var appRegistry: null
    property var tabletWindowService: null
    property var slideOverService: null
    property bool active: false
    property var windows: []
    property var parkedWindows: []
    property bool isPortrait: false
    property var waylandToplevelLookup: null

    readonly property var parkedList: ListUtil.toArray(root.parkedWindows)

    signal closeRequested()
    signal homeReturnRequested()

    property bool _closingOverlay: false
    readonly property bool keepVisible: active || _closingOverlay
    property int closeDispatchDelayMs: root.waylandToplevelLookup ? 45 : 0

    property var _closingAddresses: ({})
    property var _dismissedAddresses: ({})
    property var _pendingDismissals: ({})
    property var _pendingCloseDispatches: ({})
    property var _windowByAddress: ({})
    property bool _closeEmittedForSession: false
    property int _prevWindowCount: 0
    property int selectedIndex: 0

    function _activateCardAt(idx) {
        if (idx < 0 || idx >= cardsModel.count) return;
        const entry = cardsModel.get(idx);
        if (!entry || !entry.address) return;
        const addr = String(entry.address);
        const wObj = root._windowForAddress(addr);
        if (root.tabletWindowService && root.tabletWindowService.isAwaitingSplitPartner) {
            const priAddr = (root.tabletWindowService.splitPair && root.tabletWindowService.splitPair.primary)
                ? String(root.tabletWindowService.splitPair.primary)
                : "";
            if (addr && addr !== priAddr) {
                root.tabletWindowService.pairSplitSecondary(addr);
            }
            root.closeRequested();
            return;
        }
        if (root.tabletWindowService
                && Profile.isTabletFullscreen
                && !(typeof root.tabletWindowService.isWindowInSplit === "function"
                    ? root.tabletWindowService.isWindowInSplit(addr)
                    : root.tabletWindowService.isSplitActive)
                && !(wObj && wObj.floating)) {
            root.tabletWindowService.maximize(addr);
        } else {
            CompositorAdapter.focusToplevel(addr);
        }
        root.closeRequested();
    }

    function _stepSelection(delta) {
        const count = cardsModel.count;
        if (count <= 0) return;
        root.selectedIndex = ((root.selectedIndex + delta) % count + count) % count;
        recentsGrid.positionViewAtIndex(root.selectedIndex, GridView.Contain);
    }

    readonly property var displayWindows: RecentsLayoutModel.filterVisibleWindows(
        root.windows,
        root._dismissedAddresses
    )

    readonly property var gridMetrics: RecentsLayoutModel.computeGridMetrics(
        gridHost.width > 0
            ? gridHost.width
            : Math.max(320, (root.width > 0 ? root.width : (root.isPortrait ? 1068 : 1600)) - (root.isPortrait ? 48 : 72)),
        gridHost.height > 0
            ? gridHost.height
            : Math.max(320, (root.height > 0 ? root.height : (root.isPortrait ? 1600 : 1068)) - (120 + Profile.navBarHeight)),
        Math.max(cardsModel.count, displayWindows.length),
        root.isPortrait
    )

    function _cloneMap(obj) {
        const out = {};
        if (!obj || typeof obj !== "object") return out;
        for (let k in obj) {
            if (Object.prototype.hasOwnProperty.call(obj, k)) {
                out[k] = obj[k];
            }
        }
        return out;
    }

    function _windowForAddress(addr) {
        const key = RecentsLayoutModel.normalizeAddress(addr);
        if (!key) return null;
        return _windowByAddress[key] || null;
    }

    function isAddressClosing(addr) {
        const key = RecentsLayoutModel.normalizeAddress(addr);
        return key.length > 0 && Boolean(_closingAddresses[key]);
    }

    function isAddressDismissed(addr) {
        const key = RecentsLayoutModel.normalizeAddress(addr);
        return key.length > 0 && Boolean(_dismissedAddresses[key]);
    }

    function _hasPendingDismissals() {
        for (let k in _pendingDismissals) {
            if (Object.prototype.hasOwnProperty.call(_pendingDismissals, k)) {
                return true;
            }
        }
        return false;
    }

    function _toList(val) {
        if (!val || typeof val === "string" || typeof val.length !== "number") return [];
        const out = [];
        for (let i = 0; i < val.length; i++) out.push(val[i]);
        return out;
    }

    function remainingWindowCount() {
        const list = _toList(windows);
        let remaining = 0;
        for (let i = 0; i < list.length; i++) {
            const w = list[i];
            const addr = w ? RecentsLayoutModel.normalizeAddress(w.address) : "";
            if (!addr || (!isAddressClosing(addr) && !isAddressDismissed(addr))) {
                remaining++;
            }
        }
        return remaining;
    }

    function _scheduleNextDismissTimer() {
        let earliest = -1;
        for (let k in _pendingDismissals) {
            if (!Object.prototype.hasOwnProperty.call(_pendingDismissals, k)) continue;
            const due = Number(_pendingDismissals[k]);
            if (earliest < 0 || due < earliest) {
                earliest = due;
            }
        }
        if (earliest < 0) {
            dismissFinishTimer.stop();
            return;
        }
        if (Theme.reducedMotion) {
            dismissFinishTimer.interval = 0;
            dismissFinishTimer.restart();
            return;
        }
        const remainingMs = Math.max(1, Math.ceil(earliest - Date.now()));
        dismissFinishTimer.interval = remainingMs;
        dismissFinishTimer.restart();
    }

    function _scheduleCloseDispatchTimer() {
        let earliest = -1;
        for (let k in _pendingCloseDispatches) {
            if (!Object.prototype.hasOwnProperty.call(_pendingCloseDispatches, k)) continue;
            const due = Number(_pendingCloseDispatches[k]);
            if (earliest < 0 || due < earliest) {
                earliest = due;
            }
        }
        if (earliest < 0) {
            closeDispatchTimer.stop();
            return;
        }
        const remainingMs = Math.max(1, Math.ceil(earliest - Date.now()));
        closeDispatchTimer.interval = remainingMs;
        closeDispatchTimer.restart();
    }

    function _flushQueuedCloseDispatches(flushAll) {
        const now = Date.now();
        const ready = [];
        const nextQueue = {};
        for (let k in _pendingCloseDispatches) {
            if (!Object.prototype.hasOwnProperty.call(_pendingCloseDispatches, k)) continue;
            if (flushAll || Number(_pendingCloseDispatches[k]) <= now + 5) {
                ready.push(k);
            } else {
                nextQueue[k] = _pendingCloseDispatches[k];
            }
        }
        _pendingCloseDispatches = nextQueue;
        if (flushAll) {
            closeDispatchTimer.stop();
        } else {
            _scheduleCloseDispatchTimer();
        }
        for (let i = 0; i < ready.length; i++) {
            CompositorAdapter.closeToplevel(ready[i]);
        }
    }

    function _queueCloseDispatch(key) {
        if (!key) return;
        const delayMs = Math.max(0, Number(root.closeDispatchDelayMs) || 0);
        if (delayMs <= 0) {
            CompositorAdapter.closeToplevel(key);
            return;
        }
        const nextQueue = _cloneMap(_pendingCloseDispatches);
        if (!Object.prototype.hasOwnProperty.call(nextQueue, key)) {
            nextQueue[key] = Date.now() + delayMs;
            _pendingCloseDispatches = nextQueue;
            _scheduleCloseDispatchTimer();
        }
    }

    function _processPendingDismissals() {
        const now = Date.now();
        const ready = [];
        const nextPending = {};
        for (let k in _pendingDismissals) {
            if (!Object.prototype.hasOwnProperty.call(_pendingDismissals, k)) continue;
            if (Theme.reducedMotion || Number(_pendingDismissals[k]) <= now + 5) {
                ready.push(k);
            } else {
                nextPending[k] = _pendingDismissals[k];
            }
        }

        if (ready.length > 0) {
            const nextClosing = _cloneMap(_closingAddresses);
            const nextDismissed = _cloneMap(_dismissedAddresses);
            for (let i = 0; i < ready.length; i++) {
                const key = ready[i];
                delete nextClosing[key];
                nextDismissed[key] = true;
            }
            _pendingDismissals = nextPending;
            _closingAddresses = nextClosing;
            _dismissedAddresses = nextDismissed;
            _syncCardsModel();

            if (active && remainingWindowCount() === 0 && !_hasPendingDismissals()) {
                _emitCloseAndHome();
            }
        } else {
            _pendingDismissals = nextPending;
        }
        _scheduleNextDismissTimer();
    }

    function _pruneMaps() {
        const current = {};
        const list = _toList(windows);
        for (let i = 0; i < list.length; i++) {
            const addr = list[i] ? RecentsLayoutModel.normalizeAddress(list[i].address) : "";
            if (addr) current[addr] = true;
        }

        const nextDismissed = {};
        let dismissedChanged = false;
        for (let dk in _dismissedAddresses) {
            if (!Object.prototype.hasOwnProperty.call(_dismissedAddresses, dk)) continue;
            if (current[dk]) {
                nextDismissed[dk] = _dismissedAddresses[dk];
            } else {
                dismissedChanged = true;
            }
        }
        if (dismissedChanged) {
            _dismissedAddresses = nextDismissed;
        }

        const nextClosing = {};
        let closingChanged = false;
        for (let ck in _closingAddresses) {
            if (!Object.prototype.hasOwnProperty.call(_closingAddresses, ck)) continue;
            if (current[ck] || Object.prototype.hasOwnProperty.call(_pendingDismissals, ck)) {
                nextClosing[ck] = _closingAddresses[ck];
            } else {
                closingChanged = true;
            }
        }
        if (closingChanged) {
            _closingAddresses = nextClosing;
        }
    }

    function _syncCardsModel() {
        const visibleList = RecentsLayoutModel.filterVisibleWindows(
            root.windows,
            root._dismissedAddresses
        );

        const nextCache = {};
        const visibleByAddr = {};
        const desired = [];
        const desiredSet = {};

        for (let i = 0; i < visibleList.length; i++) {
            const w = visibleList[i];
            if (!w) continue;
            const addr = RecentsLayoutModel.normalizeAddress(w.address);
            const appId = String(w.className || w["class"] || w.appId || "");
            const title = String(w.title || appId || "Window");
            if (addr) {
                nextCache[addr] = w;
                visibleByAddr[addr] = true;
                desiredSet[addr] = true;
            }
            desired.push({
                address: addr,
                appId: appId,
                title: title
            });
        }

        // Preserve any fast-exiting card in its relative slot while its fly-away runs
        for (let c = 0; c < cardsModel.count; c++) {
            const item = cardsModel.get(c);
            const cAddr = RecentsLayoutModel.normalizeAddress(item.address);
            if (!cAddr || desiredSet[cAddr]) continue;
            if (_closingAddresses[cAddr] && !_dismissedAddresses[cAddr]) {
                const insertAt = Math.min(c, desired.length);
                desired.splice(insertAt, 0, {
                    address: cAddr,
                    appId: String(item.appId || ""),
                    title: String(item.title || "Window")
                });
                desiredSet[cAddr] = true;
                // Do not copy stale _windowByAddress[cAddr] (may retain a dead HyprlandToplevel).
            }
        }

        _windowByAddress = nextCache;

        // Remove cards no longer desired (triggers GridView.displaced glide)
        for (let r = cardsModel.count - 1; r >= 0; r--) {
            const rAddr = RecentsLayoutModel.normalizeAddress(cardsModel.get(r).address);
            if (!rAddr || !desiredSet[rAddr]) {
                cardsModel.remove(r, 1);
            }
        }

        // Insert / reorder / update entries without recreating untouched delegates
        for (let j = 0; j < desired.length; j++) {
            const target = desired[j];
            let foundIdx = -1;
            for (let s = j; s < cardsModel.count; s++) {
                if (cardsModel.get(s).address === target.address) {
                    foundIdx = s;
                    break;
                }
            }
            if (foundIdx >= 0) {
                if (foundIdx !== j) {
                    cardsModel.move(foundIdx, j, 1);
                }
                const cur = cardsModel.get(j);
                if (cur.appId !== target.appId) {
                    cardsModel.setProperty(j, "appId", target.appId);
                }
                if (cur.title !== target.title) {
                    cardsModel.setProperty(j, "title", target.title);
                }
            } else {
                cardsModel.insert(j, target);
            }
        }
    }

    function _resetSessionState() {
        _flushQueuedCloseDispatches(true);
        dismissFinishTimer.stop();
        _closingAddresses = ({});
        _dismissedAddresses = ({});
        _pendingDismissals = ({});
        _closeEmittedForSession = false;
        _prevWindowCount = _toList(windows).length;
        _syncCardsModel();
    }

    function _emitCloseAndHome() {
        if (_closeEmittedForSession) return;
        _closeEmittedForSession = true;
        homeReturnRequested();
        closeRequested();
    }

    function _requestCloseCard(addr) {
        const key = RecentsLayoutModel.normalizeAddress(addr);
        if (!key || _closingAddresses[key] || _dismissedAddresses[key]) return;

        const nextClosing = _cloneMap(_closingAddresses);
        nextClosing[key] = true;
        _closingAddresses = nextClosing;

        const nextPending = _cloneMap(_pendingDismissals);
        nextPending[key] = Date.now() + (Theme.reducedMotion ? 0 : 210);
        _pendingDismissals = nextPending;
        _scheduleNextDismissTimer();

        _queueCloseDispatch(key);
    }

    function _restoreParkedWindow(entry) {
        if (!entry || !entry.address) return;
        const addr = String(entry.address);
        const activeWsId = (CompositorAdapter.activeWorkspace && typeof CompositorAdapter.activeWorkspace.id === "number")
            ? CompositorAdapter.activeWorkspace.id
            : 1;
        if (entry.kind === "stash") {
            if (root.tabletWindowService && typeof root.tabletWindowService.unstashWindow === "function") {
                const ok = root.tabletWindowService.unstashWindow(addr);
                if (!ok) {
                    CompositorAdapter.stashFloating(addr, false, activeWsId, null);
                    CompositorAdapter.focusToplevel(addr);
                }
            } else {
                CompositorAdapter.stashFloating(addr, false, activeWsId, null);
                CompositorAdapter.focusToplevel(addr);
            }
        } else if (entry.kind === "slideover") {
            if (root.slideOverService && typeof root.slideOverService.attach === "function") {
                root.slideOverService.attach(addr);
            } else {
                CompositorAdapter.setSlideOverHidden(addr, false, activeWsId);
                CompositorAdapter.focusToplevel(addr);
            }
        }
        root.closeRequested();
    }

    function _closeParkedWindow(entry) {
        if (!entry || !entry.address) return;
        CompositorAdapter.closeToplevel(String(entry.address));
    }

    onActiveChanged: {
        if (active) {
            root.selectedIndex = 0;
            closeOverlayAnim.stop();
            closeTransitionTimer.stop();
            _closingOverlay = false;
            _resetSessionState();
            if (Theme.reducedMotion) {
                gridHost.opacity = 1.0;
                gridHost.scale = 1.0;
            } else {
                openOverlayAnim.restart();
            }
        } else {
            openOverlayAnim.stop();
            _flushQueuedCloseDispatches(true);
            if (Theme.reducedMotion) {
                closeOverlayAnim.stop();
                closeTransitionTimer.stop();
                _closingOverlay = false;
                gridHost.opacity = 0.0;
                gridHost.scale = 0.94;
                _resetSessionState();
            } else {
                _closingOverlay = true;
                closeOverlayAnim.restart();
                closeTransitionTimer.restart();
            }
        }
    }

    onWindowsChanged: {
        _pruneMaps();
        _syncCardsModel();
        const count = _toList(windows).length;
        const remaining = remainingWindowCount();
        if (active && _prevWindowCount > 0 && remaining === 0 && !_hasPendingDismissals()) {
            _emitCloseAndHome();
        }
        _prevWindowCount = count;
    }

    Component.onCompleted: {
        gridHost.opacity = root.active ? 1.0 : 0.0;
        gridHost.scale = 1.0;
        _prevWindowCount = _toList(windows).length;
        _syncCardsModel();
    }

    Component.onDestruction: {
        _flushQueuedCloseDispatches(true);
    }

    ListModel {
        id: cardsModel
    }

    Timer {
        id: dismissFinishTimer
        repeat: false
        onTriggered: root._processPendingDismissals()
    }

    Timer {
        id: closeDispatchTimer
        repeat: false
        onTriggered: root._flushQueuedCloseDispatches(false)
    }

    Timer {
        id: closeTransitionTimer
        interval: Theme.reducedMotion ? 0 : 190
        repeat: false
        onTriggered: {
            root._closingOverlay = false;
            root._resetSessionState();
        }
    }

    ParallelAnimation {
        id: openOverlayAnim
        NumberAnimation {
            target: gridHost
            property: "opacity"
            from: 0.0
            to: 1.0
            duration: Theme.reducedMotion ? 0 : 200
            easing.type: Easing.OutQuint
        }
        NumberAnimation {
            target: gridHost
            property: "scale"
            from: 1.05
            to: 1.0
            duration: Theme.reducedMotion ? 0 : 200
            easing.type: Easing.OutQuint
        }
    }

    ParallelAnimation {
        id: closeOverlayAnim
        NumberAnimation {
            target: gridHost
            property: "opacity"
            to: 0.0
            duration: Theme.reducedMotion ? 0 : 200
            easing.type: Easing.OutQuint
        }
        NumberAnimation {
            target: gridHost
            property: "scale"
            to: 0.94
            duration: Theme.reducedMotion ? 0 : 200
            easing.type: Easing.OutQuint
        }
    }

    Rectangle {
        id: backdropScrim
        objectName: "recentsScrim"
        anchors.fill: parent
        color: Theme.scrim
        opacity: root.active ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.reducedMotion ? 0 : 200
                easing.type: Easing.OutQuint
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: root.active
            onClicked: root.closeRequested()
        }
    }

    Item {
        anchors.fill: parent
        focus: root.active
        Keys.onEscapePressed: root.closeRequested()
        Keys.onLeftPressed: function(event) {
            root._stepSelection(-1);
            event.accepted = true;
        }
        Keys.onRightPressed: function(event) {
            root._stepSelection(1);
            event.accepted = true;
        }
        Keys.onUpPressed: function(event) {
            root._stepSelection(-Math.max(1, root.gridMetrics.columns || 1));
            event.accepted = true;
        }
        Keys.onDownPressed: function(event) {
            root._stepSelection(Math.max(1, root.gridMetrics.columns || 1));
            event.accepted = true;
        }
        Keys.onTabPressed: function(event) {
            root._stepSelection(1);
            event.accepted = true;
        }
        Keys.onBacktabPressed: function(event) {
            root._stepSelection(-1);
            event.accepted = true;
        }
        Keys.onReturnPressed: function(event) {
            root._activateCardAt(root.selectedIndex);
            event.accepted = true;
        }
        Keys.onEnterPressed: function(event) {
            root._activateCardAt(root.selectedIndex);
            event.accepted = true;
        }
        Keys.onSpacePressed: function(event) {
            root._activateCardAt(root.selectedIndex);
            event.accepted = true;
        }

        Item {
            id: gridHost
            objectName: "recentsGridHost"
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.topMargin: 56
            anchors.leftMargin: root.isPortrait ? 24 : 36
            anchors.rightMargin: root.isPortrait ? 24 : 36
            anchors.bottomMargin: (parkedShelf.visible ? (parkedShelf.height + 28) : 64) + Profile.navBarHeight
            transformOrigin: Item.Center

            GridView {
                id: recentsGrid
                objectName: "recentsGrid"
                cellWidth: root.gridMetrics.cardWidth + root.gridMetrics.spacingX
                cellHeight: root.gridMetrics.cardHeight + root.gridMetrics.spacingY
                readonly property int usedCols: Math.max(1, Math.min(root.gridMetrics.columns, Math.max(1, cardsModel.count)))
                width: usedCols * cellWidth
                height: Math.min(
                    parent.height,
                    contentHeight > 0
                        ? contentHeight
                        : (root.gridMetrics.gridHeight + root.gridMetrics.spacingY)
                )
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.max(0, Math.round((parent.height - height) / 2))
                interactive: contentHeight > height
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
                clip: contentHeight > height
                model: cardsModel

                displaced: Transition {
                    NumberAnimation {
                        properties: "x,y"
                        duration: Theme.reducedMotion ? 0 : 220
                        easing.type: Easing.OutCubic
                    }
                }

                delegate: Item {
                    id: cardWrap
                    objectName: "recentsCard_" + cardWrap.index
                    required property int index
                    required property string address
                    required property string appId
                    required property string title

                    width: recentsGrid.cellWidth
                    height: recentsGrid.cellHeight

                    readonly property var windowObj: root._windowForAddress(cardWrap.address)
                    readonly property var waylandSource: (!cardWrap.isClosing && root.waylandToplevelLookup && cardWrap.windowObj)
                        ? root.waylandToplevelLookup(cardWrap.windowObj)
                        : null
                    readonly property var appInfo: root.appRegistry ? root.appRegistry.byId(cardWrap.appId) : null
                    readonly property bool isClosing: root.isAddressClosing(cardWrap.address)
                    readonly property bool isFocused: !!(cardWrap.windowObj && (cardWrap.windowObj.focused || cardWrap.windowObj.active
                        || (CompositorAdapter.activeToplevel && CompositorAdapter.activeToplevel.address === cardWrap.address)))

                    property real dragOffsetY: 0
                    property bool _dragCanceled: false
                    property bool _dragActiveSincePress: false

                    Item {
                        id: cardSlot
                        anchors.centerIn: parent
                        width: root.gridMetrics.cardWidth
                        height: root.gridMetrics.cardHeight

                        Item {
                            id: cardSurface
                            objectName: "recentsCardSurface_" + cardWrap.index
                            enabled: !cardWrap.isClosing
                            x: 0
                            width: parent.width
                            height: parent.height
                            y: cardWrap.isClosing
                                ? -(root.gridMetrics.cardHeight + 90)
                                : cardWrap.dragOffsetY
                            scale: cardWrap.isClosing
                                ? 0.84
                                : (1.0 - Math.min(0.10, Math.max(0, -cardWrap.dragOffsetY) / 1200))
                            opacity: cardWrap.isClosing
                                ? 0.0
                                : Math.max(0.2, 1.0 - Math.max(0, -cardWrap.dragOffsetY) / 240)
                            transformOrigin: Item.Center

                            Behavior on y {
                                enabled: !swipeCloseDrag.active
                                NumberAnimation {
                                    duration: Theme.reducedMotion ? 0 : (cardWrap.isClosing ? 200 : 220)
                                    easing.type: cardWrap.isClosing ? Easing.OutCubic : Easing.OutBack
                                    easing.overshoot: 1.15
                                }
                            }

                            Behavior on scale {
                                enabled: !swipeCloseDrag.active
                                NumberAnimation {
                                    duration: Theme.reducedMotion ? 0 : (cardWrap.isClosing ? 200 : 220)
                                    easing.type: Easing.OutCubic
                                }
                            }

                            Behavior on opacity {
                                enabled: !swipeCloseDrag.active
                                NumberAnimation {
                                    duration: Theme.reducedMotion ? 0 : 200
                                    easing.type: Easing.OutCubic
                                }
                            }

                            // Compact iPadOS card header directly above the rounded preview
                            Item {
                                id: cardHeader
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: 48

                                Row {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 4
                                    anchors.right: closeBtn.left
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 8

                                    AppIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        appId: cardWrap.appId
                                        label: cardWrap.title
                                        iconSource: cardWrap.appInfo ? (cardWrap.appInfo.iconSource || "") : ""
                                        iconSize: 26
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Math.max(40, parent.width - 34)
                                        text: cardWrap.title
                                        color: Theme.inkHi
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(13)
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                    }
                                }

                                IconButton {
                                    id: closeBtn
                                    objectName: "recentsCloseBtn_" + cardWrap.index
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    iconText: "✕"
                                    variant: "tonal"
                                    accessibleLabel: "Close window"
                                    onClicked: root._requestCloseCard(cardWrap.address)
                                }
                            }

                            // Architectural Mineral preview card with topSparkActive on focused window
                            ChamferSurface {
                                id: previewBox
                                objectName: "recentsPreview_" + cardWrap.index
                                anchors.top: cardHeader.bottom
                                anchors.topMargin: 8
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                chamferTL: false
                                chamferTR: true
                                chamferBL: false
                                chamferBR: false
                                chamferSize: Theme.chamferLg
                                fillColor: Theme.flintBase
                                borderColor: (cardWrap.index === root.selectedIndex)
                                    ? Theme.focusRing
                                    : (cardWrap.isFocused ? Theme.sparkAmber : Theme.hairlineOuter)
                                borderWidth: (cardWrap.index === root.selectedIndex) ? 2 : Theme.borderWidth
                                topSparkActive: cardWrap.isFocused
                                sparkColor: Theme.sparkAmber
                                clip: true
                                Accessible.role: Accessible.Button
                                Accessible.name: cardWrap.title

                                ScreencopyView {
                                    id: screencopy
                                    objectName: "recentsScreencopy_" + cardWrap.index
                                    anchors.fill: parent
                                    captureSource: (root.keepVisible && !cardWrap.isClosing) ? cardWrap.waylandSource : null
                                    live: false
                                    visible: hasContent && !cardWrap.isClosing
                                }

                                Column {
                                    visible: !screencopy.hasContent
                                    anchors.centerIn: parent
                                    spacing: 10

                                    AppIcon {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        appId: cardWrap.appId
                                        label: cardWrap.title
                                        iconSource: cardWrap.appInfo ? (cardWrap.appInfo.iconSource || "") : ""
                                        iconSize: 64
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: Math.max(80, previewBox.width - 48)
                                        horizontalAlignment: Text.AlignHCenter
                                        text: cardWrap.appId || cardWrap.title
                                        color: Theme.inkMuted
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.px(12)
                                        elide: Text.ElideRight
                                    }
                                }

                                Item {
                                    id: previewGestureLayer
                                    anchors.fill: parent

                                    DragHandler {
                                        id: swipeCloseDrag
                                        target: null
                                        xAxis.enabled: false
                                        yAxis.enabled: true
                                        dragThreshold: 6
                                        onActiveChanged: {
                                            if (active) {
                                                cardWrap._dragCanceled = false;
                                                cardWrap._dragActiveSincePress = true;
                                                const dy = centroid.scenePosition.y - centroid.scenePressPosition.y;
                                                cardWrap.dragOffsetY = Math.min(0, dy);
                                            } else {
                                                const shouldClose = !cardWrap._dragCanceled && cardWrap.dragOffsetY <= -72;
                                                cardWrap._dragCanceled = false;
                                                if (shouldClose) {
                                                    root._requestCloseCard(cardWrap.address);
                                                } else {
                                                    cardWrap.dragOffsetY = 0;
                                                }
                                            }
                                        }
                                        onActiveTranslationChanged: {
                                            if (active) {
                                                const dy = centroid.scenePosition.y - centroid.scenePressPosition.y;
                                                cardWrap.dragOffsetY = Math.min(0, dy);
                                            }
                                        }
                                        onCanceled: {
                                            cardWrap._dragCanceled = true;
                                            cardWrap.dragOffsetY = 0;
                                        }
                                    }

                                    HoverHandler {
                                        enabled: !Profile.isTablet
                                        cursorShape: Qt.PointingHandCursor
                                    }

                                    TapHandler {
                                        id: previewTap
                                        gesturePolicy: TapHandler.ReleaseWithinBounds
                                        onPressedChanged: {
                                            if (pressed) {
                                                cardWrap._dragActiveSincePress = false;
                                            }
                                        }
                                        onTapped: {
                                            if (cardWrap._dragActiveSincePress || swipeCloseDrag.active || cardWrap.isClosing) {
                                                cardWrap._dragActiveSincePress = false;
                                                return;
                                            }
                                            root.selectedIndex = cardWrap.index;
                                            root._activateCardAt(cardWrap.index);
                                        }
                                    }
                                }

                                // Matte chamfered mineral action strip in bottom-right corner (zero blur/glass)
                                ChamferSurface {
                                    id: actionPill
                                    objectName: "recentsActionPill_" + cardWrap.index
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.margins: 10
                                    width: actionRow.implicitWidth + 16
                                    height: 56
                                    chamferTL: false
                                    chamferTR: true
                                    chamferBL: false
                                    chamferBR: false
                                    chamferSize: Theme.chamferSm
                                    fillColor: Theme.flintBase
                                    borderColor: Theme.hairlineOuter
                                    borderWidth: Theme.borderWidth

                                    // Block background pill taps from falling through to previewTap
                                    MouseArea {
                                        anchors.fill: parent
                                    }

                                    Row {
                                        id: actionRow
                                        anchors.centerIn: parent
                                        spacing: 8

                                        IconButton {
                                            objectName: "recentsSplitBtn_" + cardWrap.index
                                            iconText: "󰤼"
                                            variant: "ghost"
                                            accessibleLabel: "Split window"
                                            onClicked: {
                                                if (root.tabletWindowService) {
                                                    root.tabletWindowService.enterSplit(cardWrap.address, "");
                                                } else {
                                                    CompositorAdapter.snapToplevel(cardWrap.address, "left");
                                                }
                                                root.closeRequested();
                                            }
                                        }

                                        IconButton {
                                            objectName: "recentsFreeformBtn_" + cardWrap.index
                                            iconText: "󰖲"
                                            variant: "ghost"
                                            accessibleLabel: "Freeform window"
                                            onClicked: {
                                                if (root.tabletWindowService) {
                                                    root.tabletWindowService.toggleFreeform(cardWrap.address);
                                                } else {
                                                    CompositorAdapter.focusToplevel(cardWrap.address);
                                                    CompositorAdapter.toggleFloat(cardWrap.address);
                                                }
                                                root.closeRequested();
                                            }
                                        }

                                        IconButton {
                                            objectName: "recentsSlideOverBtn_" + cardWrap.index
                                            visible: root.slideOverService !== null && root.slideOverService.enabled
                                            iconText: "󰯌"
                                            variant: "ghost"
                                            accessibleLabel: "Slide Over window"
                                            onClicked: {
                                                if (root.slideOverService) {
                                                    root.slideOverService.attach(cardWrap.address);
                                                }
                                                root.closeRequested();
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Text {
                visible: cardsModel.count === 0 && !root._hasPendingDismissals() && !root._closeEmittedForSession
                anchors.centerIn: parent
                text: "No open windows"
                color: Theme.inkHi
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(16)
                font.weight: Font.Medium
            }
        }

        // Architectural Mineral shelf for windows parked in special:pf-stash / special:pf-slideover.
        ChamferSurface {
            id: parkedShelf
            objectName: "recentsParkedShelf"
            visible: root.parkedList.length > 0
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: root.isPortrait ? 24 : 36
            anchors.rightMargin: root.isPortrait ? 24 : 36
            anchors.bottomMargin: 16 + Profile.navBarHeight
            height: parkedShelfCol.implicitHeight + 20
            chamferSize: Theme.chamferMd
            fillColor: Theme.flintBase
            borderColor: Theme.hairlineOuter
            borderWidth: Theme.borderWidth
            insetHairline: true
            topSparkActive: true
            sparkColor: Theme.sparkAmber
            opacity: root.active ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.reducedMotion ? 0 : 200
                    easing.type: Easing.OutQuint
                }
            }

            // Prevent taps on shelf padding from falling through to backdropScrim.
            MouseArea {
                anchors.fill: parent
            }

            Column {
                id: parkedShelfCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 8

                Row {
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "PARKED (STASH / SLIDE OVER)"
                        color: Theme.flintTextMuted
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(10)
                        font.letterSpacing: 0.8
                        font.weight: Font.Medium
                    }

                    InlayBadge {
                        anchors.verticalCenter: parent.verticalCenter
                        text: String(root.parkedList.length)
                        active: false
                        showCornerNotch: false
                        fontPixelSize: Theme.px(10)
                        horizontalPadding: 6
                        verticalPadding: 2
                    }
                }

                ListView {
                    id: parkedShelfList
                    objectName: "recentsParkedList"
                    width: parent.width
                    height: 56
                    orientation: ListView.Horizontal
                    spacing: 10
                    clip: true
                    interactive: contentWidth > width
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
                    model: root.parkedList

                    delegate: ChamferSurface {
                        id: parkedChip
                        objectName: "recentsParkedItem_" + parkedChip.index
                        required property var modelData
                        required property int index
                        readonly property var appInfo: (root.appRegistry && modelData && modelData.appId)
                            ? root.appRegistry.byId(String(modelData.appId))
                            : null

                        width: 248
                        height: 56
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: restoreTap.pressed ? Theme.surfacePress : Theme.flintPlate
                        borderColor: Theme.hairlineOuter
                        borderWidth: Theme.borderWidth

                        Item {
                            id: parkedRestoreArea
                            objectName: "recentsParkedRestoreBtn_" + parkedChip.index
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.right: parkedCloseBtn.left

                            Row {
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                anchors.right: parent.right
                                anchors.rightMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8

                                AppIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    appId: String(parkedChip.modelData.appId || "")
                                    label: String(parkedChip.modelData.title || "")
                                    iconSource: parkedChip.appInfo ? (parkedChip.appInfo.iconSource || "") : ""
                                    iconSize: 24
                                }

                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(40, parent.width - 32)
                                    spacing: 3

                                    Text {
                                        width: parent.width
                                        text: String(parkedChip.modelData.title || parkedChip.modelData.appId || "Window")
                                        color: Theme.chalkText
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(12)
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                    }

                                    InlayBadge {
                                        text: String(parkedChip.modelData.badge || "STASHED")
                                        active: parkedChip.modelData.kind === "slideover"
                                        showCornerNotch: false
                                        fontPixelSize: Theme.px(9)
                                        horizontalPadding: 5
                                        verticalPadding: 1
                                    }
                                }
                            }

                            TapHandler {
                                id: restoreTap
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: root._restoreParkedWindow(parkedChip.modelData)
                            }
                        }

                        IconButton {
                            id: parkedCloseBtn
                            objectName: "recentsParkedCloseBtn_" + parkedChip.index
                            anchors.right: parent.right
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            buttonSize: 48
                            iconText: "✕"
                            variant: "ghost"
                            accessibleLabel: "Close parked window"
                            onClicked: root._closeParkedWindow(parkedChip.modelData)
                        }
                    }
                }
            }
        }
    }
}
