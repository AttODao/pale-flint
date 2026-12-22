// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"

// Architectural Mineral plate wrapper delegating rendering to ChamferSurface.
// Preserves legacy Surface properties (elevation, showTopHighlight, radius) alongside mineral flags.
ChamferSurface {
    id: root

    // "panel" | "tonal" | "high" | "solid"
    property string elevation: "panel"
    property bool tonal: false
    property bool elevated: false
    property bool bordered: true
    property bool showTopHighlight: true
    property int radius: Theme.chamferMd
    property color color: {
        if (tonal || elevation === "tonal") return Theme.isMineral ? Theme.flintPlate : Theme.surfaceTonal;
        if (elevated || elevation === "high") return Theme.surfaceHigh;
        if (elevation === "solid") return Theme.flintBase;
        return Theme.isMineral ? Theme.flintBase : Theme.surface;
    }

    readonly property real _resolvedChamfer: Math.min(Math.max(0, radius), Theme.chamferLg)

    chamferSize: root._resolvedChamfer
    fillColor: root.color
    borderColor: Theme.hairlineOuter
    borderWidth: root.bordered ? Theme.borderWidth : 0
    insetHairline: root.showTopHighlight && root.width > root._resolvedChamfer * 2 + 12 && root.height > 12
    insetColor: Theme.hairlineInner
    clip: true
}
