import QtQuick
import "../../../core"
import "../../../components"

// Pale Chalk chamfered APPS inlay badge with 4px sparkAmber top-right corner notch.
Item {
    id: root

    property var bar: null
    readonly property bool moduleVisible: true
    readonly property bool isWindowed: Profile.isTabletWindowed

    implicitWidth: launcherBadge.implicitWidth
    implicitHeight: isWindowed ? 28 : 22
    width: implicitWidth
    height: implicitHeight

    InlayBadge {
        id: launcherBadge
        anchors.fill: parent
        text: "APPS"
        active: true
        showCornerNotch: true
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferSm
        fontPixelSize: Theme.px(root.isWindowed ? 11 : 10)
        horizontalPadding: root.isWindowed ? 10 : 8
        verticalPadding: root.isWindowed ? 5 : 3
        clickable: true
        onClicked: if (root.bar) root.bar.launcherRequested()
    }
}
