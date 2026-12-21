import QtQuick
import "../../../core"

// Privacy capture indicator with distinct glyphs (screen/camera/mic) instead of bare amber dot.
Item {
    id: root

    property var bar: null
    readonly property bool isTab: Profile.isTablet
    readonly property bool screenActive: !!(bar && bar.privacyState && bar.privacyState.screenActive)
    readonly property bool micActive: !!(bar && bar.privacyState && bar.privacyState.micActive)
    readonly property bool cameraActive: !!(bar && bar.privacyState && bar.privacyState.cameraActive)
    readonly property bool moduleVisible: !!(bar && bar.showPrivacyDot)
    readonly property int _hitH: bar ? Math.max(Theme.touchTargetMin, Number(bar.barBaseHeight || bar.implicitHeight || 0)) : Theme.touchTargetMin

    implicitWidth: Math.max(Theme.touchTargetMin, privRow.implicitWidth + 10)
    implicitHeight: _hitH
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: root.visible && root.moduleVisible
    Accessible.role: Accessible.Button
    Accessible.name: {
        const parts = [];
        if (root.screenActive) parts.push("画面録画中");
        if (root.cameraActive) parts.push("カメラ使用中");
        if (root.micActive || parts.length === 0) parts.push("マイク使用中");
        return parts.join("・");
    }

    Keys.onReturnPressed: function(event) { if (root.bar) root.bar.privacyPopoverOpen = !root.bar.privacyPopoverOpen; event.accepted = true; }
    Keys.onEnterPressed: function(event) { if (root.bar) root.bar.privacyPopoverOpen = !root.bar.privacyPopoverOpen; event.accepted = true; }
    Keys.onSpacePressed: function(event) { if (root.bar) root.bar.privacyPopoverOpen = !root.bar.privacyPopoverOpen; event.accepted = true; }

    Rectangle {
        anchors.centerIn: parent
        width: Math.max(22, privRow.implicitWidth + 8)
        height: 22
        radius: 0
        color: "transparent"
        border.width: root.activeFocus ? 2 : 0
        border.color: Theme.focusRing

        Row {
            id: privRow
            anchors.centerIn: parent
            spacing: 3

            Text {
                visible: root.screenActive
                text: "󰍹"
                color: Theme.dangerOxide
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(11)
            }

            Text {
                visible: root.cameraActive
                text: "󰄀"
                color: Theme.sparkAmber
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(11)
            }

            Text {
                visible: root.micActive || (!root.screenActive && !root.cameraActive)
                text: "󰍬"
                color: Theme.sparkAmber
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(11)
            }
        }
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
