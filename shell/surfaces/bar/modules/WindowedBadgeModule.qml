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
    readonly property bool isMultitaskActive: isWindowed || isLaptopOnTablet
    readonly property bool moduleVisible: Profile.isTablet || isLaptopOnTablet
    readonly property bool canToggle: Profile.isTablet || isLaptopOnTablet

    implicitWidth: badge.implicitWidth
    implicitHeight: (Profile.isTablet || isLaptopOnTablet) ? 28 : 22
    width: implicitWidth
    height: implicitHeight

    InlayBadge {
        id: badge
        anchors.fill: parent
        text: root.modeLabel
        active: root.isMultitaskActive
        showCornerNotch: root.isMultitaskActive
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferSm
        fontPixelSize: Theme.px(10)
        horizontalPadding: 8
        verticalPadding: 3
        clickable: root.canToggle
        onClicked: {
            if (root.isLaptopOnTablet) {
                Profile.setConvergenceOverride("tablet");
            } else if (root.isWindowed) {
                Profile.setTabletDisplayMode("fullscreen");
            } else if (Profile.isTabletFullscreen) {
                Profile.setTabletDisplayMode("windowed");
            }
        }
    }
}
