import QtQuick
import "../../../core"
import "../../../components"

// Mode badge displaying HOME / WINDOWED / SPLIT / SLIDE.
// Uses Pale Chalk inlay + sparkAmber corner notch when in an active multitask mode.
Item {
    id: root

    property var bar: null
    readonly property bool isHome: !!(bar && bar.isHomeVisible)
    readonly property bool isSplit: !!(bar && bar.isSplitActive)
    readonly property bool isSlide: !!(bar && bar.isSlideOverActive)
    readonly property bool isWindowed: Profile.isTabletWindowed
    readonly property string modeLabel: isHome
        ? "HOME"
        : (isSlide ? "SLIDE" : (isSplit ? "SPLIT" : (isWindowed ? "WINDOWED" : "FULL")))
    readonly property bool isMultitaskActive: isSplit || isSlide || isWindowed
    readonly property bool moduleVisible: isWindowed || (!Profile.isTabletFullscreen && (isHome || isSplit || isSlide))

    implicitWidth: badge.implicitWidth
    implicitHeight: isWindowed ? 28 : 22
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
        clickable: root.isWindowed
        onClicked: {
            if (root.isWindowed) {
                Profile.setTabletDisplayMode("fullscreen");
            }
        }
    }
}
