pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/ExtraDimModel.js" as DimModel

// Android 12+-style click-through Extra Dim overlay (Feature T1).
// Strictly capped at MAX_INTENSITY (0.75) so the display can never be blacked out.
PanelWindow {
    id: root

    readonly property bool dimEnabled: {
        if (Config.display && Config.display.extraDim !== undefined) {
            if (typeof Config.display.extraDim === "boolean") {
                return Config.display.extraDim;
            }
            if (typeof Config.display.extraDim === "object" && Config.display.extraDim !== null) {
                return !!Config.display.extraDim.enable;
            }
        }
        return false;
    }

    readonly property real dimIntensity: {
        if (Config.display && typeof Config.display.extraDimIntensity === "number") {
            return DimModel.clampIntensity(Config.display.extraDimIntensity);
        }
        if (Config.display && Config.display.extraDim && typeof Config.display.extraDim === "object"
                && typeof Config.display.extraDim.intensity === "number") {
            return DimModel.clampIntensity(Config.display.extraDim.intensity);
        }
        return DimModel.DEFAULT_INTENSITY;
    }

    readonly property real targetAlpha: DimModel.overlayAlpha(dimEnabled, dimIntensity)

    visible: dimEnabled || scrimRect.opacity > 0.005

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusiveZone: -1
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-extra-dim"
    color: "transparent"

    // Empty input region guarantees 100% click-through for touch and pointer input.
    mask: Region {}

    function setEnabled(on) {
        Config.setStateValue("display.extraDim.enable", !!on);
    }

    function toggle() {
        setEnabled(!dimEnabled);
    }

    function setIntensity(val) {
        const clamped = DimModel.clampIntensity(val);
        Config.setStateValue("display.extraDim.intensity", clamped);
    }

    function handleIpc(action, arg) {
        const act = String(action || "toggle").trim().toLowerCase();
        if (act === "on" || act === "enable" || act === "true") {
            setEnabled(true);
        } else if (act === "off" || act === "disable" || act === "false") {
            setEnabled(false);
        } else if (act === "set") {
            const parsed = Number(arg);
            if (!isNaN(parsed)) {
                setIntensity(parsed);
                setEnabled(true);
            }
        } else {
            toggle();
        }
    }

    Rectangle {
        id: scrimRect
        anchors.fill: parent
        color: "#000000"
        opacity: root.targetAlpha

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.motionStandard
                easing.type: Easing.OutCubic
            }
        }
    }
}
