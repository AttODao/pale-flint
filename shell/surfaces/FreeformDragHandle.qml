pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/FreeformStashModel.js" as Stash
import "../compositor"
import "../components"

// Lightweight touch drag/edge-stash handle for active non-SlideOver Freeform windows
// when legacyFreeformHeader is false. Dragging smoothly moves the floating window;
// dropping within 40px of the left or right screen edge stashes it into FreeformStashTab.
PanelWindow {
    id: root

    property var tabletWindowService: null
    property var slideOverService: null
    property bool isHomeVisible: false
    property bool gameModeActive: false
    property bool anyOverlayOpen: false

    readonly property var activeWin: CompositorAdapter.activeToplevel
    readonly property string winAddress: activeWin ? String(activeWin.address || "") : ""
    readonly property bool winFloating: !!(activeWin && (
        activeWin.floating === true
        || (activeWin.lastIpcObject && activeWin.lastIpcObject.floating === true)
    ))
    readonly property bool inSlideOver: !!(
        slideOverService
        && winAddress.length > 0
        && (typeof slideOverService.isInStack === "function"
            ? slideOverService.isInStack(winAddress)
            : (typeof slideOverService.hasAddress === "function" && slideOverService.hasAddress(winAddress)))
    )
    readonly property var monitorRect: {
        const mon = CompositorAdapter.focusedMonitor;
        if (mon) {
            const rect = CompositorAdapter.logicalMonitorRect(mon);
            let w = rect.width > 0 ? rect.width : 1600;
            let h = rect.height > 0 ? rect.height : 1068;
            if (Profile.isPortrait && w > h) {
                const tmp = w;
                w = h;
                h = tmp;
            }
            return { width: w, height: h };
        }
        return Profile.isPortrait ? { width: 1068, height: 1600 } : { width: 1600, height: 1068 };
    }
    readonly property int topReservePx: (!Profile.isTabletFullscreen || (Config.bar && Config.bar.tabletAlwaysVisible === true && (!Config.bar || Config.bar.tabletReserveSpace !== false)))
        ? Profile.barHeight
        : 0
    readonly property var liveGeom: Stash.computeDragHandleGeometry(
        activeWin ? Number(activeWin.x || 0) : 0,
        activeWin ? Number(activeWin.y || 0) : 0,
        activeWin ? Number(activeWin.width || 0) : 0,
        monitorRect.width,
        monitorRect.height,
        topReservePx,
        Profile.navBarHeight
    )

    property bool _dragging: false
    property bool _dragCanceled: false
    property var _frozenGeom: null
    property real _dragStartWinX: 0
    property real _dragStartWinY: 0
    property real _dragWinW: 0
    property real _dragWinH: 0
    property string _stashArmedEdge: ""
    property bool _hasPendingMove: false
    property real _pendingMoveX: 0
    property real _pendingMoveY: 0

    function _flushPendingMove() {
        if (!root._hasPendingMove) return;
        root._hasPendingMove = false;
        if (root.winAddress && root._dragWinW > 0 && root._dragWinH > 0) {
            CompositorAdapter.moveResizeFloating(
                root.winAddress,
                root._pendingMoveX,
                root._pendingMoveY,
                root._dragWinW,
                root._dragWinH
            );
        }
    }

    FrameAnimation {
        id: dragVsyncThrottle
        running: root._dragging && root._hasPendingMove
        onTriggered: root._flushPendingMove()
    }

    readonly property var displayGeom: (_dragging && _frozenGeom) ? _frozenGeom : liveGeom

    visible: Profile.isTablet
        && !isHomeVisible
        && !gameModeActive
        && !anyOverlayOpen
        && winAddress.length > 0
        && winFloating
        && !inSlideOver
        && !(Config.tablet && Config.tablet.legacyFreeformHeader === true)

    anchors {
        top: true
        left: true
    }
    margins {
        top: displayGeom.y
        left: displayGeom.x
    }
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-freeform-drag-handle"
    color: "transparent"

    implicitWidth: displayGeom.width
    implicitHeight: displayGeom.height

    onVisibleChanged: {
        if (!visible) {
            _dragging = false;
            _dragCanceled = false;
            _frozenGeom = null;
            _stashArmedEdge = "";
            _hasPendingMove = false;
        }
    }

    ChamferSurface {
        id: handlePlate
        anchors.fill: parent
        chamferSize: Theme.chamferSm
        fillColor: Theme.flintBase
        borderColor: root._stashArmedEdge.length > 0
            ? Theme.sparkAmber
            : (root._dragging ? Theme.sparkAmber : Theme.hairlineOuter)
        borderWidth: Theme.borderWidth
        opacity: root._dragging ? 1.0 : 0.88

        Rectangle {
            visible: root._stashArmedEdge.length === 0
            anchors.centerIn: parent
            width: root._dragging ? 56 : 44
            height: 4
            radius: 0
            color: root._dragging ? Theme.sparkAmber : Theme.chalkText

            Behavior on width {
                NumberAnimation {
                    duration: Theme.snapFastMs
                    easing.type: Easing.OutCubic
                }
            }
        }

        Text {
            visible: root._stashArmedEdge.length > 0
            anchors.centerIn: parent
            text: "STASH"
            color: Theme.sparkAmber
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(10)
            font.weight: Font.Bold
            font.letterSpacing: 1
        }

        DragHandler {
            id: freeformDrag
            objectName: "freeformDragHandler"
            target: null
            dragThreshold: 6
            acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Mouse | PointerDevice.Stylus
            grabPermissions: PointerHandler.CanTakeOverFromAnything

            onActiveChanged: {
                if (active) {
                    const win = root.activeWin;
                    if (!win || !win.address) return;
                    root._dragCanceled = false;
                    root._frozenGeom = {
                        x: root.liveGeom.x,
                        y: root.liveGeom.y,
                        width: root.liveGeom.width,
                        height: root.liveGeom.height
                    };
                    root._dragStartWinX = Number(win.x || 0);
                    root._dragStartWinY = Number(win.y || 0);
                    root._dragWinW = Number(win.width || 0);
                    root._dragWinH = Number(win.height || 0);
                    root._stashArmedEdge = "";
                    root._dragging = true;
                } else {
                    const canceled = root._dragCanceled;
                    const armed = root._stashArmedEdge;
                    const addr = root.winAddress;
                    if (!canceled) {
                        root._flushPendingMove();
                    } else {
                        root._hasPendingMove = false;
                    }
                    root._dragging = false;
                    root._dragCanceled = false;
                    root._frozenGeom = null;
                    root._stashArmedEdge = "";
                    if (!canceled && armed.length > 0 && addr && root.tabletWindowService) {
                        root.tabletWindowService.stashWindow(addr);
                    }
                }
            }

            onActiveTranslationChanged: {
                if (!active || !root.winAddress || !root._frozenGeom) return;
                const dx = activeTranslation.x;
                const dy = activeTranslation.y;
                const pointerX = root._frozenGeom.x + centroid.pressPosition.x + dx;
                const edge = Stash.classifyEdgeStashDrop(pointerX, root.monitorRect.width);
                root._stashArmedEdge = edge;
                if (root._dragWinW > 0 && root._dragWinH > 0) {
                    const nextX = Math.round(root._dragStartWinX + dx);
                    const nextY = Math.max(root.topReservePx, Math.round(root._dragStartWinY + dy));
                    root._pendingMoveX = nextX;
                    root._pendingMoveY = nextY;
                    root._hasPendingMove = true;
                }
            }

            onCanceled: {
                root._dragCanceled = true;
                root._hasPendingMove = false;
                root._dragging = false;
                root._frozenGeom = null;
                root._stashArmedEdge = "";
            }
        }
    }
}
