pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/SplitDividerModel.js" as SplitModel
import "../compositor"

// Interactive 28px Split View boundary drag handle (tablet only).
// Dragging previews live snap presets ([0.33, 0.5, 0.67]) or pane dismissal
// (<= 0.16 / >= 0.84) via SnapPreviewOverlay; double-tapping swaps panes.
PanelWindow {
    id: root

    property var tabletWindowService: null
    property bool isHomeVisible: false

    signal previewZoneRequested(string zone, real ratio)
    signal previewHideRequested()

    readonly property bool isPortrait: Profile.isPortrait || CompositorAdapter.isPortrait(null)
    readonly property real currentSplitRatio: tabletWindowService ? tabletWindowService.splitRatio : 0.5
    readonly property var monitorRect: {
        const mon = CompositorAdapter.focusedMonitor;
        if (mon) {
            const rect = CompositorAdapter.logicalMonitorRect(mon);
            return {
                width: rect.width > 0 ? rect.width : 1600,
                height: rect.height > 0 ? rect.height : 1068
            };
        }
        return { width: 1600, height: 1068 };
    }
    readonly property int statusReservePx: (!Profile.isTabletFullscreen || (Config.bar && Config.bar.tabletAlwaysVisible === true && (!Config.bar || Config.bar.tabletReserveSpace !== false)))
        ? Profile.barHeight
        : 0
    readonly property int usableHeightPx: Math.max(SplitModel.DIVIDER_THICKNESS, monitorRect.height - statusReservePx - Profile.navBarHeight)
    // PanelWindow uses default ExclusionMode.Normal, which already excludes StatusBar and NavBar.
    readonly property var dividerGeom: SplitModel.computeDividerGeometry(
        currentSplitRatio,
        monitorRect.width,
        usableHeightPx,
        isPortrait,
        0,
        0
    )
    readonly property real baseAxisPosPx: isPortrait
        ? (dividerGeom.y + SplitModel.DIVIDER_THICKNESS / 2)
        : (dividerGeom.x + SplitModel.DIVIDER_THICKNESS / 2)

    property bool _dragCanceled: false
    property real _lastDragPosPx: 0
    property double _lastTapMs: 0

    visible: Profile.isTablet
        && !isHomeVisible
        && !!tabletWindowService
        && tabletWindowService.isSplitActive

    anchors {
        top: true
        bottom: !isPortrait
        left: true
        right: isPortrait
    }
    margins {
        top: isPortrait ? dividerGeom.y : 0
        left: isPortrait ? 0 : dividerGeom.x
    }
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-split-divider"
    color: "transparent"

    implicitWidth: isPortrait ? dividerGeom.width : SplitModel.DIVIDER_THICKNESS
    implicitHeight: isPortrait ? SplitModel.DIVIDER_THICKNESS : dividerGeom.height

    function _effectiveSpanPx() {
        return Math.max(1, isPortrait ? usableHeightPx : monitorRect.width);
    }

    function _classifyAt(posPx) {
        return SplitModel.classifyDividerDrag(posPx, _effectiveSpanPx(), SplitModel.SNAP_PRESETS);
    }

    function _emitLivePreview(res) {
        if (!res) return;
        const zone = (res.action === "snap" && root.isPortrait) ? "split-top" : res.previewZone;
        const ratio = res.action === "snap" ? res.ratio : 1.0;
        root.previewZoneRequested(zone, ratio);
    }

    function _commitRelease(posPx) {
        const svc = root.tabletWindowService;
        if (!svc || !svc.isSplitActive) return;
        const pair = svc.splitPair;
        const res = _classifyAt(posPx);
        if (res.action === "dismiss-primary") {
            const target = (pair && pair.secondary) ? pair.secondary : (pair ? pair.primary : "");
            if (target) svc.maximize(target);
        } else if (res.action === "dismiss-secondary") {
            const target = (pair && pair.primary) ? pair.primary : "";
            if (target) svc.maximize(target);
        } else if (res.action === "snap") {
            svc.setSplitRatio(res.ratio);
        }
    }

    onVisibleChanged: {
        if (!visible) {
            _dragCanceled = false;
            root.previewHideRequested();
        }
    }

    Item {
        id: handleArea
        anchors.fill: parent

        Rectangle {
            anchors.centerIn: parent
            width: root.isPortrait ? root.dividerGeom.grabberWidth + (dividerDrag.active ? 10 : 0) : root.dividerGeom.grabberWidth + (dividerDrag.active ? 2 : 0)
            height: root.isPortrait ? root.dividerGeom.grabberHeight + (dividerDrag.active ? 2 : 0) : root.dividerGeom.grabberHeight + (dividerDrag.active ? 10 : 0)
            radius: Math.round(Math.min(width, height) / 2)
            color: dividerDrag.active ? Theme.accent : Theme.inkMuted
            opacity: dividerDrag.active ? 0.96 : 0.68

            Behavior on width {
                NumberAnimation {
                    duration: Theme.motionFast
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on height {
                NumberAnimation {
                    duration: Theme.motionFast
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.motionFast
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on color {
                ColorAnimation {
                    duration: Theme.motionFast
                }
            }
        }

        DragHandler {
            id: dividerDrag
            target: null
            xAxis.enabled: !root.isPortrait
            yAxis.enabled: root.isPortrait
            dragThreshold: 8
            acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Mouse | PointerDevice.Stylus
            grabPermissions: PointerHandler.CanTakeOverFromAnything

            onActiveChanged: {
                if (active) {
                    root._dragCanceled = false;
                    const delta = root.isPortrait ? activeTranslation.y : activeTranslation.x;
                    root._lastDragPosPx = root.baseAxisPosPx + delta;
                    root._emitLivePreview(root._classifyAt(root._lastDragPosPx));
                } else {
                    const canceled = root._dragCanceled;
                    const finalPos = root._lastDragPosPx;
                    root._dragCanceled = false;
                    root.previewHideRequested();
                    if (!canceled) {
                        root._commitRelease(finalPos);
                    }
                }
            }

            onActiveTranslationChanged: {
                if (!active) return;
                const delta = root.isPortrait ? activeTranslation.y : activeTranslation.x;
                root._lastDragPosPx = root.baseAxisPosPx + delta;
                root._emitLivePreview(root._classifyAt(root._lastDragPosPx));
            }

            onCanceled: {
                root._dragCanceled = true;
                root.previewHideRequested();
            }
        }

        TapHandler {
            id: dividerTap
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: {
                const now = Date.now();
                if (root._lastTapMs > 0 && (now - root._lastTapMs) <= 320) {
                    root._lastTapMs = 0;
                    if (root.tabletWindowService && root.tabletWindowService.isSplitActive) {
                        root.tabletWindowService.swapSplit();
                    }
                } else {
                    root._lastTapMs = now;
                }
            }
        }
    }
}
