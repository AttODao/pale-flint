pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Wayland
import "../core"
import "../compositor"
import "../components"

// Inner content of RecentsOverview, decoupled from PanelWindow/WlrLayershell so
// qmltestrunner can interactively verify touch close, swipe-up, and auto-close.
Item {
    id: root

    property var appRegistry: null
    property var tabletWindowService: null
    property var slideOverService: null
    property bool active: false
    property var windows: []
    property bool isPortrait: false
    property var waylandToplevelLookup: null

    signal closeRequested()

    property int _prevWindowCount: 0

    onActiveChanged: {
        _prevWindowCount = Array.isArray(windows) ? windows.length : 0;
    }

    onWindowsChanged: {
        const count = Array.isArray(windows) ? windows.length : 0;
        if (active && _prevWindowCount > 0 && count === 0) {
            closeRequested();
        }
        _prevWindowCount = count;
    }

    PopupScrim {
        anchors.fill: parent
        active: root.active
        onDismissed: root.closeRequested()
    }

    Item {
        anchors.fill: parent
        focus: root.active
        Keys.onEscapePressed: root.closeRequested()

        Item {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.topMargin: 56
            anchors.leftMargin: 32
            anchors.rightMargin: 32
            anchors.bottomMargin: 76 + Profile.navBarHeight

            ListView {
                id: carousel
                objectName: "recentsCarousel"
                anchors.centerIn: parent
                width: Math.min(parent.width, contentWidth)
                height: root.isPortrait ? 436 : 484
                orientation: ListView.Horizontal
                spacing: 22
                clip: false
                model: root.windows

                delegate: Item {
                    id: cardWrap
                    objectName: "recentsCard_" + cardWrap.index
                    required property var modelData
                    required property int index

                    readonly property string winAddress: String(cardWrap.modelData.address || "")
                    readonly property string winAppId: String(cardWrap.modelData.className || cardWrap.modelData.class || cardWrap.modelData.appId || "")
                    readonly property string winTitle: String(cardWrap.modelData.title || winAppId || "Window")
                    readonly property var waylandSource: root.waylandToplevelLookup ? root.waylandToplevelLookup(cardWrap.modelData) : null
                    readonly property var appInfo: root.appRegistry ? root.appRegistry.byId(winAppId) : null

                    property real dragOffsetY: 0
                    property bool _dragCanceled: false
                    property bool _dragActiveSincePress: false

                    width: root.isPortrait ? 308 : 376
                    height: root.isPortrait ? 420 : 468

                    Surface {
                        x: 0
                        y: cardWrap.dragOffsetY
                        width: parent.width
                        height: parent.height
                        opacity: Math.max(0.25, 1.0 - Math.max(0, -cardWrap.dragOffsetY) / 220)
                        radius: 24
                        elevation: "panel"

                        Column {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 12

                            // Header: AppIcon + Title + Single Close '×' button
                            Item {
                                id: cardHeader
                                width: parent.width
                                height: Math.max(40, Profile.minTouchTarget)

                                Row {
                                    anchors.left: parent.left
                                    anchors.right: closeBtn.left
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 10

                                    AppIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        appId: cardWrap.winAppId
                                        label: cardWrap.winTitle
                                        iconSource: cardWrap.appInfo ? (cardWrap.appInfo.iconSource || "") : ""
                                        iconSize: 32
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Math.max(60, parent.width - 42)
                                        text: cardWrap.winTitle
                                        color: Theme.inkHi
                                        font.family: Theme.fontSans
                                        font.pixelSize: 14
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                    }
                                }

                                IconButton {
                                    id: closeBtn
                                    objectName: "recentsCloseBtn_" + cardWrap.index
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    iconText: "✕"
                                    variant: "tonal"
                                    buttonSize: 36
                                    accessibleLabel: "Close window"
                                    onClicked: CompositorAdapter.closeToplevel(cardWrap.winAddress)
                                }
                            }

                            // Live ScreencopyView preview with AppIcon fallback + swipe-up to close
                            Rectangle {
                                id: previewBox
                                objectName: "recentsPreview_" + cardWrap.index
                                width: parent.width
                                height: Math.max(120, parent.height - cardHeader.height - cardActions.height - 24)
                                radius: 14
                                color: Theme.surfaceSolid
                                border.width: 1
                                border.color: Theme.hairline
                                clip: true

                                ScreencopyView {
                                    id: screencopy
                                    anchors.fill: parent
                                    captureSource: root.active ? cardWrap.waylandSource : null
                                    live: root.active && cardWrap.waylandSource !== null
                                    visible: hasContent
                                }

                                Column {
                                    visible: !screencopy.hasContent
                                    anchors.centerIn: parent
                                    spacing: 10

                                    AppIcon {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        appId: cardWrap.winAppId
                                        label: cardWrap.winTitle
                                        iconSource: cardWrap.appInfo ? (cardWrap.appInfo.iconSource || "") : ""
                                        iconSize: 64
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: cardWrap.winAppId || cardWrap.winTitle
                                        color: Theme.inkMuted
                                        font.family: Theme.fontMono
                                        font.pixelSize: 12
                                    }
                                }

                                DragHandler {
                                    id: swipeCloseDrag
                                    target: null
                                    xAxis.enabled: false
                                    yAxis.enabled: true
                                    onActiveChanged: {
                                        if (active) {
                                            cardWrap._dragCanceled = false;
                                            cardWrap._dragActiveSincePress = true;
                                            const dy = centroid.scenePosition.y - centroid.scenePressPosition.y;
                                            cardWrap.dragOffsetY = Math.min(0, dy);
                                        } else {
                                            const shouldClose = !cardWrap._dragCanceled && cardWrap.dragOffsetY <= -80;
                                            cardWrap.dragOffsetY = 0;
                                            cardWrap._dragCanceled = false;
                                            if (shouldClose) {
                                                CompositorAdapter.closeToplevel(cardWrap.winAddress);
                                            }
                                        }
                                    }
                                    onActiveTranslationChanged: {
                                        if (active) {
                                            const dy = centroid.scenePosition.y - centroid.scenePressPosition.y;
                                            cardWrap.dragOffsetY = Math.min(0, dy);
                                        }
                                    }
                                    onCanceled: {
                                        cardWrap._dragCanceled = true;
                                        cardWrap.dragOffsetY = 0;
                                    }
                                }

                                TapHandler {
                                    id: previewTap
                                    gesturePolicy: TapHandler.ReleaseWithinBounds
                                    onPressedChanged: {
                                        if (pressed) {
                                            cardWrap._dragActiveSincePress = false;
                                        }
                                    }
                                    onTapped: {
                                        if (cardWrap._dragActiveSincePress || swipeCloseDrag.active) {
                                            cardWrap._dragActiveSincePress = false;
                                            return;
                                        }
                                        CompositorAdapter.focusToplevel(cardWrap.winAddress);
                                        root.closeRequested();
                                    }
                                }
                            }

                            // Bottom 3-icon action bar: Split, Freeform & Focus/Maximize (no duplicate close)
                            Row {
                                id: cardActions
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 14

                                IconButton {
                                    iconText: "󰤼"
                                    variant: "tonal"
                                    buttonSize: 44
                                    accessibleLabel: "Split window"
                                    onClicked: {
                                        if (root.tabletWindowService) {
                                            root.tabletWindowService.enterSplit(cardWrap.winAddress, "");
                                        } else {
                                            CompositorAdapter.snapToplevel(cardWrap.winAddress, "left");
                                        }
                                        root.closeRequested();
                                    }
                                }

                                IconButton {
                                    iconText: "󰖲"
                                    variant: "tonal"
                                    buttonSize: 44
                                    accessibleLabel: "Freeform window"
                                    onClicked: {
                                        if (root.tabletWindowService) {
                                            root.tabletWindowService.toggleFreeform(cardWrap.winAddress);
                                        } else {
                                            CompositorAdapter.focusToplevel(cardWrap.winAddress);
                                            CompositorAdapter.toggleFloat(cardWrap.winAddress);
                                        }
                                        root.closeRequested();
                                    }
                                }

                                IconButton {
                                    visible: root.slideOverService !== null && root.slideOverService.enabled
                                    iconText: "󰯌"
                                    variant: "tonal"
                                    buttonSize: 44
                                    accessibleLabel: "Slide Over window"
                                    onClicked: {
                                        if (root.slideOverService) {
                                            root.slideOverService.attach(cardWrap.winAddress);
                                        }
                                        root.closeRequested();
                                    }
                                }

                                IconButton {
                                    iconText: "󰊓"
                                    variant: "accent"
                                    buttonSize: 44
                                    accessibleLabel: "Focus window"
                                    onClicked: {
                                        if (root.tabletWindowService && Profile.isTabletFullscreen) {
                                            root.tabletWindowService.maximize(cardWrap.winAddress);
                                        } else {
                                            CompositorAdapter.focusToplevel(cardWrap.winAddress);
                                        }
                                        root.closeRequested();
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Text {
                visible: root.windows.length === 0
                anchors.centerIn: parent
                text: "No open windows"
                color: Theme.inkHi
                font.family: Theme.fontSans
                font.pixelSize: 16
                font.weight: Font.Medium
            }
        }
    }
}
