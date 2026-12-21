import QtQuick
import "../../../core"
import "../../../components"

// Chamfered CTRL button turning Pale Chalk inlay when Control Center is open.
// Right-click opens Session Menu so bar keeps direct session access.
Item {
    id: root

    property var bar: null
    readonly property bool active: !!(bar && bar.controlCenterOpen)
    readonly property bool moduleVisible: true

    implicitWidth: ctrlBadge.implicitWidth
    implicitHeight: 22
    width: implicitWidth
    height: implicitHeight

    InlayBadge {
        id: ctrlBadge
        anchors.fill: parent
        text: "CTRL"
        active: root.active
        showCornerNotch: root.active
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferSm
        fontPixelSize: Theme.px(10)
        horizontalPadding: 8
        verticalPadding: 3
        clickable: true
        onClicked: if (root.bar) root.bar.controlCenterRequested()
    }

    TapHandler {
        acceptedButtons: Qt.RightButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.bar) root.bar.sessionMenuRequested()
    }
}
