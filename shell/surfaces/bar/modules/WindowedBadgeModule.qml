import QtQuick
import "../../../core"
import "../../../components"

// Mode badge displaying HOME / CONVERGED / WINDOWED / LAPTOP / SPLIT / SLIDE.
// Uses Pale Chalk inlay + sparkAmber corner notch when in an active multitask mode.
Item {
    id: root

    property var bar: null
    readonly property bool isHome: !!(bar && bar.isHomeVisible)
    readonly property bool isSplit: !!(bar && bar.isSplitActive)
    readonly property bool isSlide: !!(bar && bar.isSlideOverActive)
    readonly property bool isWindowed: Profile.isTabletWindowed
    readonly property bool isConvergedWindowed: Profile.isConverged && Profile.isTabletWindowed
    readonly property bool isLaptopOnTablet: Profile.isTabletDevice && !Profile.isTablet
    readonly property string modeLabel: isHome
        ? "HOME"
        : (isSlide
            ? "SLIDE"
            : (isSplit
                ? "SPLIT"
                : (isLaptopOnTablet
                    ? (Profile.isLaptop ? "LAPTOP" : "DESKTOP")
                    : (isConvergedWindowed
                        ? "CONVERGED"
                        : (isWindowed ? "WINDOWED" : "FULL")))))
    readonly property bool isMultitaskActive: isSplit || isSlide || isWindowed || isLaptopOnTablet
    readonly property bool moduleVisible: isWindowed || isLaptopOnTablet || (!Profile.isTabletFullscreen && (isHome || isSplit || isSlide))
    readonly property bool canToggle: isWindowed || isLaptopOnTablet

    implicitWidth: badge.implicitWidth
    implicitHeight: (isWindowed || isLaptopOnTablet) ? 28 : 22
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
        fontPixelSize: 10
        horizontalPadding: 8
        verticalPadding: 3
        clickable: root.canToggle
        onClicked: {
            if (root.isLaptopOnTablet) {
                Profile.setConvergenceOverride("tablet");
            } else if (root.isWindowed) {
                Profile.setTabletDisplayMode("fullscreen");
            }
        }
    }
}
