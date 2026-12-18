pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../compositor"
import "../compositor/ToplevelModel.js" as ToplevelModel
import "../components"

// Tablet Recents Overview: full-screen scrim + horizontal carousel of live window cards
// using ScreencopyView (graceful fallback to AppIcon card on MockAdapter or no screencopy).
// Single close '×' button in card header, swipe-up to close, bottom 2-icon actions (Split & Focus).
// Respects Profile.navBarHeight.
PanelWindow {
    id: root

    property var appRegistry: null
    property var tabletWindowService: null
    property var slideOverService: null
    property bool active: false

    visible: active

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-recents"
    color: "transparent"

    readonly property var windows: {
        const list = Array.isArray(CompositorAdapter.toplevels) ? CompositorAdapter.toplevels : [];
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const w = list[i];
            if (!w || ToplevelModel.isSpecialWorkspace(w)) continue;
            out.push(w);
        }
        return out;
    }

    readonly property bool isPortrait: CompositorAdapter.isPortrait(null)

    function open() { active = true; }
    function close() { active = false; }
    function toggle() { active = !active; }

    function _findWaylandToplevel(win) {
        if (!win) return null;
        const src = win.raw || win;
        if (src.wayland) return src.wayland;
        const wlList = (ToplevelManager.toplevels && ToplevelManager.toplevels.values)
            ? ToplevelManager.toplevels.values
            : [];
        const targetTitle = String(win.title || "");
        const targetClass = String(win.className || win.class || win.appId || "").toLowerCase();
        for (let i = 0; i < wlList.length; i++) {
            const t = wlList[i];
            if (!t) continue;
            if (targetTitle && String(t.title || "") === targetTitle) return t;
            if (targetClass && String(t.appId || "").toLowerCase() === targetClass) return t;
        }
        return null;
    }

    PopupScrim {
        anchors.fill: parent
        active: root.active
        onDismissed: root.close()
    }

    Item {
        anchors.fill: parent
        focus: root.active
        Keys.onEscapePressed: root.close()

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
                anchors.centerIn: parent
                width: Math.min(parent.width, contentWidth)
                height: root.isPortrait ? 436 : 484
                orientation: ListView.Horizontal
                spacing: 22
                clip: false
                model: root.windows

                delegate: Item {
                    id: cardWrap
                    required property var modelData
                    required property int index

                    readonly property string winAddress: String(cardWrap.modelData.address || "")
                    readonly property string winAppId: String(cardWrap.modelData.className || cardWrap.modelData.class || cardWrap.modelData.appId || "")
                    readonly property string winTitle: String(cardWrap.modelData.title || winAppId || "Window")
                    readonly property var waylandSource: root._findWaylandToplevel(cardWrap.modelData)
                    readonly property var appInfo: root.appRegistry ? root.appRegistry.byId(winAppId) : null

                    property real dragOffsetY: 0
                    property real _pressY: 0

                    width: root.isPortrait ? 308 : 376
                    height: root.isPortrait ? 420 : 468

                    Surface {
                        anchors.fill: parent
                        y: cardWrap.dragOffsetY
                        opacity: Math.max(0.25, 1.0 - Math.max(0, -cardWrap.dragOffsetY) / 220)
                        radius: 24
                        elevation: "panel"

                        Column {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 12

                            // Header: AppIcon + Title + Single Close '×' button
                            Item {
                                width: parent.width
                                height: 40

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
                                width: parent.width
                                height: parent.height - 108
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

                                MouseArea {
                                    anchors.fill: parent
                                    onPressed: function(mouse) {
                                        cardWrap._pressY = mouse.y;
                                    }
                                    onPositionChanged: function(mouse) {
                                        if (pressed) {
                                            const dy = mouse.y - cardWrap._pressY;
                                            cardWrap.dragOffsetY = Math.min(0, dy);
                                        }
                                    }
                                    onReleased: function() {
                                        if (cardWrap.dragOffsetY < -85) {
                                            CompositorAdapter.closeToplevel(cardWrap.winAddress);
                                        }
                                        cardWrap.dragOffsetY = 0;
                                    }
                                    onClicked: {
                                        CompositorAdapter.focusToplevel(cardWrap.winAddress);
                                        root.close();
                                    }
                                }
                            }

                            // Bottom 3-icon action bar: Split, Freeform & Focus/Maximize (no duplicate close)
                            Row {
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
                                        root.close();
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
                                        root.close();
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
                                        root.close();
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
                                        root.close();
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
