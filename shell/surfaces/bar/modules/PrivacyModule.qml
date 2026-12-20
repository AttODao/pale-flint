import QtQuick
import "../../../core"

Item {
    id: root

    property var bar: null
    readonly property bool isTab: Profile.isTablet
    readonly property bool moduleVisible: !!(bar && bar.showPrivacyDot)

    implicitWidth: isTab ? 40 : 28
    implicitHeight: isTab ? 40 : 28
    width: implicitWidth
    height: implicitHeight

    Rectangle {
        anchors.centerIn: parent
        width: 8
        height: 8
        radius: 4
        color: (root.bar && root.bar.privacyState && root.bar.privacyState.dotColor)
            ? root.bar.privacyState.dotColor
            : "#D97706"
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
