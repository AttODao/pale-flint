import QtQuick
import "../../../core"

// Square mineral privacy indicator (dangerOxide for screen, sparkAmber for mic).
Item {
    id: root

    property var bar: null
    readonly property bool isTab: Profile.isTablet
    readonly property bool screenActive: !!(bar && bar.privacyState && bar.privacyState.screenActive)
    readonly property bool moduleVisible: !!(bar && bar.showPrivacyDot)

    implicitWidth: isTab ? 32 : 22
    implicitHeight: isTab ? 28 : 22
    width: implicitWidth
    height: implicitHeight

    Rectangle {
        anchors.centerIn: parent
        width: 7
        height: 7
        radius: 0
        color: root.screenActive ? Theme.dangerOxide : Theme.sparkAmber
    }

    HoverHandler {
        enabled: !root.isTab
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: {
            if (root.bar) {
                root.bar.privacyPopoverOpen = !root.bar.privacyPopoverOpen;
            }
        }
    }
}
