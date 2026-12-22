// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../core"
import "../../../components"

// Shell-level mode badge displaying HOME / CONVERGED / WINDOWED / LAPTOP / DESKTOP / FULL.
// Never overwritten by per-window SPLIT / SLIDE states because clicking toggles shell mode.
Item {
    id: root

    property var bar: null
    readonly property bool isHome: !!(bar && bar.isHomeVisible)
    readonly property bool isWindowed: Profile.isTabletWindowed
    readonly property bool isConvergedWindowed: Profile.isConverged && Profile.isTabletWindowed
    readonly property bool isLaptopOnTablet: Profile.isTabletDevice && !Profile.isTablet
    readonly property string modeLabel: isLaptopOnTablet
        ? (Profile.isLaptop ? "LAPTOP" : "DESKTOP")
        : (isConvergedWindowed
            ? "CONVERGED"
            : (isWindowed ? "WINDOWED" : (isHome ? "HOME" : "FULL")))
    readonly property string modeIcon: isLaptopOnTablet
        ? "󰌢"
        : (isWindowed ? "󰕮" : (isHome ? "󰋜" : "󰊓"))
    readonly property bool isMultitaskActive: isWindowed || isLaptopOnTablet
    readonly property bool moduleVisible: Profile.isTablet || isLaptopOnTablet
    readonly property bool canToggle: Profile.isTablet || isLaptopOnTablet
    readonly property int _hitH: bar ? Math.max(Theme.touchTargetMin, Number(bar.barBaseHeight || bar.implicitHeight || 0)) : Theme.touchTargetMin

    function _toggleMode() {
        if (root.isLaptopOnTablet) {
            Profile.setConvergenceOverride("tablet");
        } else if (root.isWindowed) {
            Profile.setTabletDisplayMode("fullscreen");
        } else if (Profile.isTabletFullscreen) {
            Profile.setTabletDisplayMode("windowed");
        }
    }

    implicitWidth: Math.max(Theme.touchTargetMin, badge.implicitWidth)
    implicitHeight: _hitH
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: root.visible && root.moduleVisible && root.canToggle
    Accessible.role: Accessible.Button
    Accessible.name: root.modeLabel

    Keys.onReturnPressed: function(event) { if (root.canToggle) { root._toggleMode(); event.accepted = true; } }
    Keys.onEnterPressed: function(event) { if (root.canToggle) { root._toggleMode(); event.accepted = true; } }
    Keys.onSpacePressed: function(event) { if (root.canToggle) { root._toggleMode(); event.accepted = true; } }

    InlayBadge {
        id: badge
        anchors.centerIn: parent
        height: (Profile.isTablet || root.isLaptopOnTablet) ? 34 : 22
        iconText: Profile.isPortrait ? "" : root.modeIcon
        iconPixelSize: Theme.px(15)
        text: root.modeLabel
        active: root.isMultitaskActive
        showCornerNotch: root.isMultitaskActive
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferSm
        fontPixelSize: Theme.px((Profile.isTablet || root.isLaptopOnTablet) ? 12 : 10)
        horizontalPadding: (Profile.isTablet || root.isLaptopOnTablet) ? (Profile.isPortrait ? 8 : 10) : 8
        verticalPadding: (Profile.isTablet || root.isLaptopOnTablet) ? 5 : 3
        borderColor: root.activeFocus ? Theme.focusRing : (root.isMultitaskActive ? Theme.chalkSurface : Theme.controlBorder)
        clickable: false
    }

    HoverHandler {
        enabled: !Profile.isTablet && root.canToggle
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        enabled: root.canToggle
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root._toggleMode()
    }
}
