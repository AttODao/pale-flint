pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/SnapPreviewModel.js" as SnapModel
import "../compositor"
import "../components"

// Architectural Mineral click-through snap/split/slideover landing preview overlay.
// Uses crisp 1px sparkAmber chamfered frame over low-alpha flint fill (zero blur).
PanelWindow {
    id: root

    property bool active: false
    property string currentZone: ""
    property var previewRect: null
    property real splitRatio: 0.5

    readonly property bool enabledByConfig: !Config.tablet || !Config.tablet.snapPreview || Config.tablet.snapPreview.enable !== false
    readonly property int previewDurationMs: (Config.tablet && Config.tablet.snapPreview && typeof Config.tablet.snapPreview.durationMs === "number")
        ? Math.max(120, Math.round(Config.tablet.snapPreview.durationMs))
        : 420

    visible: active || frame.opacity > 0.01

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-snap-preview"
    color: "transparent"

    // Empty input region guarantees 100% click-through for touch and pointer input.
    mask: Region {}

    function showZone(zone, ratio, persistent) {
        if (!enabledByConfig) return false;
        const mon = CompositorAdapter.focusedMonitor;
        const monPortrait = mon ? CompositorAdapter.isPortrait(mon) : false;
        const fallbackW = mon ? Number(monPortrait ? (mon.height || 1068) : (mon.width || 1600)) : 1600;
        const fallbackH = mon ? Number(monPortrait ? (mon.width || 1600) : (mon.height || 1068)) : 1068;
        const vpW = root.width > 0 ? root.width : fallbackW;
        const vpH = root.height > 0 ? root.height : fallbackH;
        const usedRatio = (ratio !== undefined && ratio !== null && !isNaN(Number(ratio)))
            ? Number(ratio)
            : splitRatio;
        const rect = SnapModel.computeZoneRect(
            zone,
            vpW,
            vpH,
            0,
            0,
            {
                splitRatio: usedRatio,
                margin: 12,
                slideOverRatio: (Config.tablet && Config.tablet.slideOver && typeof Config.tablet.slideOver.widthRatio === "number")
                    ? Config.tablet.slideOver.widthRatio
                    : 0.28,
                slideOverMinWidth: (Config.tablet && Config.tablet.slideOver && typeof Config.tablet.slideOver.minWidth === "number")
                    ? Config.tablet.slideOver.minWidth
                    : 340,
                slideOverMaxWidth: (Config.tablet && Config.tablet.slideOver && typeof Config.tablet.slideOver.maxWidth === "number")
                    ? Config.tablet.slideOver.maxWidth
                    : 440
            }
        );
        if (!rect) return false;
        splitRatio = usedRatio;
        currentZone = rect.zone;
        previewRect = rect;
        active = true;
        if (persistent === true) {
            hideTimer.stop();
        } else {
            hideTimer.interval = Theme.reducedMotion ? Math.min(previewDurationMs, 240) : previewDurationMs;
            hideTimer.restart();
        }
        return true;
    }

    function hide() {
        hideTimer.stop();
        active = false;
    }

    Timer {
        id: hideTimer
        interval: root.previewDurationMs
        repeat: false
        onTriggered: root.active = false
    }

    Item {
        anchors.fill: parent

        ChamferSurface {
            id: frame
            x: root.previewRect ? root.previewRect.x : 12
            y: root.previewRect ? root.previewRect.y : (Profile.barHeight + 12)
            width: root.previewRect ? root.previewRect.width : 400
            height: root.previewRect ? root.previewRect.height : 300
            chamferSize: Theme.chamferMd
            // Low-alpha flint fill (#381e2125 equivalent, zero blur).
            fillColor: Qt.rgba(Theme.flintBase.r, Theme.flintBase.g, Theme.flintBase.b, 56 / 255)
            borderColor: Theme.sparkAmber
            borderWidth: Theme.borderWidth
            insetHairline: false
            opacity: root.active ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.panelTransitionMs
                    easing.type: Easing.OutQuart
                }
            }
            Behavior on x {
                NumberAnimation {
                    duration: Theme.snapFastMs
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on y {
                NumberAnimation {
                    duration: Theme.snapFastMs
                    easing.type: Easing.OutCubic
                }
            }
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

            InlayBadge {
                visible: !!(root.previewRect && root.previewRect.label && root.previewRect.label.length > 0)
                anchors.centerIn: parent
                text: root.previewRect ? String(root.previewRect.label || "") : ""
                active: true
                showCornerNotch: true
                fontPixelSize: 11
                horizontalPadding: 12
                verticalPadding: 6
            }
        }
    }
}
