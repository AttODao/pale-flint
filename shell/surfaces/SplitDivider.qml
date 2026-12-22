pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/SplitDividerModel.js" as SplitModel
import "../compositor"

// Interactive 48px masked Split View boundary drag handle (tablet only).
// Visual bar stays crisp (12px) while input is accepted only inside the centered
// 48x140 (landscape) / 140x48 (portrait) handle Region so adjacent scrollbars stay usable.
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
        && tabletWindowService.isSplitPaired
        && tabletWindowService.isSplitActiveOnCurrentWorkspace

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

    mask: Region {
        item: dividerGrabMask
    }

    Item {
        id: dividerGrabMask
        objectName: "dividerGrabMask"
        x: root.dividerGeom.maskX
        y: root.dividerGeom.maskY
        width: root.dividerGeom.maskWidth
        height: root.dividerGeom.maskHeight
    }

    function _effectiveSpanPx() {
        return Math.max(1, isPortrait ? usableHeightPx : monitorRect.width);
    }

    function _classifyAt(posPx) {
        const presets = (root.tabletWindowService && root.tabletWindowService.splitPresets)
            ? root.tabletWindowService.splitPresets
            : SplitModel.SNAP_PRESETS;
        return SplitModel.classifyDividerDrag(posPx, _effectiveSpanPx(), presets);
    }

    function _emitLivePreview(res) {
        if (!res) return;
        const zone = (res.action === "snap" && root.isPortrait) ? "split-top" : res.previewZone;
        const ratio = res.action === "snap" ? res.ratio : 1.0;
        root.previewZoneRequested(zone, ratio);
    }

    function _commitRelease(posPx) {
        const svc = root.tabletWindowService;
        if (!svc || !svc.isSplitActiveOnCurrentWorkspace) return;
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

    Rectangle {
        id: handleArea
        anchors.fill: parent
        color: "transparent"

        Rectangle {
            id: visualBar
            objectName: "splitDividerVisualBar"
            anchors.centerIn: parent
            width: root.dividerGeom.visualWidth
            height: root.dividerGeom.visualHeight
            color: Theme.flintBase

            // 1px outer hairlines along both sides of the matte split divider.
            Rectangle {
                anchors.top: parent.top
                anchors.bottom: root.isPortrait ? undefined : parent.bottom
                anchors.left: parent.left
                anchors.right: root.isPortrait ? parent.right : undefined
                width: root.isPortrait ? undefined : Theme.borderWidth
                height: root.isPortrait ? Theme.borderWidth : undefined
                color: Theme.hairlineOuter
            }

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.top: root.isPortrait ? undefined : parent.top
                anchors.right: parent.right
                anchors.left: root.isPortrait ? parent.left : undefined
                width: root.isPortrait ? undefined : Theme.borderWidth
                height: root.isPortrait ? Theme.borderWidth : undefined
                color: Theme.hairlineOuter
            }

            Rectangle {
                anchors.centerIn: parent
                width: root.isPortrait
                    ? (root.dividerGeom.grabberWidth + (dividerDrag.active ? 12 : 0))
                    : (dividerDrag.active ? 4 : root.dividerGeom.grabberWidth)
                height: root.isPortrait
                    ? (dividerDrag.active ? 4 : root.dividerGeom.grabberHeight)
                    : (root.dividerGeom.grabberHeight + (dividerDrag.active ? 12 : 0))
                radius: 0
                color: dividerDrag.active ? Theme.sparkAmber : Theme.chalkText
                opacity: dividerDrag.active ? 1.0 : 0.78

                Behavior on width {
                    NumberAnimation {
                        duration: Theme.snapFastMs
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on height {
                    NumberAnimation {
                        duration: Theme.snapFastMs
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.snapFastMs
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on color {
                    ColorAnimation {
                        duration: Theme.snapFastMs
                    }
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
                    if (root.tabletWindowService && root.tabletWindowService.isSplitActiveOnCurrentWorkspace) {
                        root.tabletWindowService.swapSplit();
                    }
                } else {
                    root._lastTapMs = now;
                }
            }
        }
    }
}
