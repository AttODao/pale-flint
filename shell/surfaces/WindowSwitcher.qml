pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell.Wayland
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../compositor"
import "../compositor/ToplevelModel.js" as ToplevelModel
import "../components"

// Desktop / Laptop MRU Alt-Tab Window Switcher HUD.
// Driven via IpcRouter switcher hold|next|prev|confirm with live ScreencopyView thumbnails.
OverlayPanelWindow {
    id: root

    property var appRegistry: null
    property int selectedIndex: 0
    property var mruOrder: []

    panelNamespace: "pale-flint-switcher"
    onDismissRequested: root.close()

    readonly property var orderedWindows: {
        const raw = ListUtil.toArray(CompositorAdapter.toplevels);
        const byAddr = {};
        for (let i = 0; i < raw.length; i++) {
            const w = raw[i];
            if (!w || ToplevelModel.isSpecialWorkspace(w)) continue;
            if (w.address) byAddr[String(w.address)] = w;
        }
        const out = [];
        const used = {};
        for (let m = 0; m < mruOrder.length; m++) {
            const addr = String(mruOrder[m]);
            if (byAddr[addr] && !used[addr]) {
                out.push(byAddr[addr]);
                used[addr] = true;
            }
        }
        for (let j = 0; j < raw.length; j++) {
            const w2 = raw[j];
            if (!w2 || ToplevelModel.isSpecialWorkspace(w2)) continue;
            const addr2 = String(w2.address || "");
            if (!addr2 || !used[addr2]) {
                out.push(w2);
                if (addr2) used[addr2] = true;
            }
        }
        return out;
    }

    onOrderedWindowsChanged: {
        if (orderedWindows.length === 0) {
            selectedIndex = 0;
            if (active) active = false;
        } else if (selectedIndex >= orderedWindows.length) {
            selectedIndex = orderedWindows.length - 1;
        } else if (selectedIndex < 0) {
            selectedIndex = 0;
        }
    }

    Connections {
        target: CompositorAdapter
        function onActiveToplevelChanged() {
            root._recordActiveToplevel();
        }
    }

    function _recordActiveToplevel() {
        const cur = CompositorAdapter.activeToplevel;
        if (!cur || !cur.address) return;
        const addr = String(cur.address);
        const next = [addr];
        for (let i = 0; i < mruOrder.length; i++) {
            if (mruOrder[i] !== addr) next.push(mruOrder[i]);
        }
        mruOrder = next;
    }

    function _findWaylandToplevel(win) {
        if (!win) return null;
        const src = win.raw || win;
        if (src && src.wayland !== undefined) return src.wayland || null;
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

    function handleAction(action) {
        if (action === "hold") {
            _recordActiveToplevel();
            if (orderedWindows.length === 0) return;
            active = true;
            selectedIndex = orderedWindows.length > 1 ? 1 : 0;
            return;
        }
        if (action === "next") {
            if (!active) {
                handleAction("hold");
                return;
            }
            if (orderedWindows.length > 0) {
                selectedIndex = (selectedIndex + 1) % orderedWindows.length;
            }
            return;
        }
        if (action === "prev") {
            if (!active) {
                handleAction("hold");
                return;
            }
            if (orderedWindows.length > 0) {
                selectedIndex = (selectedIndex - 1 + orderedWindows.length) % orderedWindows.length;
            }
            return;
        }
        if (action === "confirm") {
            confirmSelection();
        }
    }

    function confirmSelection() {
        if (!active) return;
        if (selectedIndex >= 0 && selectedIndex < orderedWindows.length) {
            const win = orderedWindows[selectedIndex];
            if (win && win.address) {
                CompositorAdapter.focusToplevel(String(win.address));
            }
        }
        active = false;
    }

    function closeWindowAt(idx) {
        if (idx < 0 || idx >= orderedWindows.length) return;
        const win = orderedWindows[idx];
        const remaining = orderedWindows.length - 1;
        if (win && win.address) {
            CompositorAdapter.closeToplevel(String(win.address));
        }
        if (remaining <= 0) {
            active = false;
            selectedIndex = 0;
        } else if (selectedIndex >= remaining) {
            selectedIndex = remaining - 1;
        }
    }

    onSelectedIndexChanged: {
        const step = 210 + 12;
        const left = selectedIndex * step;
        const right = left + 210;
        if (cardFlick.width <= 0) return;
        if (left < cardFlick.contentX) {
            cardFlick.contentX = Math.max(0, left);
        } else if (right > cardFlick.contentX + cardFlick.width) {
            cardFlick.contentX = Math.min(Math.max(0, cardFlick.contentWidth - cardFlick.width), right - cardFlick.width);
        }
    }

    Item {
        anchors.fill: parent
        focus: root.active
        Keys.onReturnPressed: root.confirmSelection()
        Keys.onEnterPressed: root.confirmSelection()
        Keys.onRightPressed: root.handleAction("next")
        Keys.onLeftPressed: root.handleAction("prev")
        Keys.onTabPressed: root.handleAction("next")
        Keys.onBacktabPressed: root.handleAction("prev")
        Keys.onEscapePressed: root.close()
        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Q || event.key === Qt.Key_Delete) {
                root.closeWindowAt(root.selectedIndex);
                event.accepted = true;
            }
        }

        ChamferSurface {
            anchors.centerIn: parent
            implicitWidth: Math.min(parent.width - 64, cardRow.implicitWidth + 32)
            implicitHeight: cardRow.implicitHeight + 32
            width: implicitWidth
            height: implicitHeight
            chamferTL: false
            chamferTR: true
            chamferBL: true
            chamferBR: false
            chamferSize: Theme.chamferLg
            fillColor: Theme.flintBase
            borderColor: Theme.hairlineOuter
            borderWidth: Theme.borderWidth
            insetHairline: true
            topSparkActive: true
            sparkColor: Theme.sparkAmber

            Flickable {
                id: cardFlick
                anchors.fill: parent
                anchors.margins: 16
                contentWidth: cardRow.implicitWidth
                clip: true
                boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds
                boundsMovement: Flickable.FollowBoundsBehavior
                flickDeceleration: Theme.flickDeceleration
                maximumFlickVelocity: Theme.flickMaxVelocity
                rebound: Transition {
                    NumberAnimation {
                        properties: "x,y"
                        duration: Theme.elasticReboundMs
                        easing.type: Easing.OutQuint
                    }
                }

                Row {
                    id: cardRow
                    spacing: 12

                    Repeater {
                        model: root.orderedWindows

                        delegate: ChamferSurface {
                            id: swCard
                            required property var modelData
                            required property int index

                            readonly property bool isOn: swCard.index === root.selectedIndex
                            readonly property string winAppId: String(swCard.modelData.className || swCard.modelData.class || swCard.modelData.appId || "")
                            readonly property string winTitle: String(swCard.modelData.title || winAppId || "Window")
                            readonly property var waylandSource: root._findWaylandToplevel(swCard.modelData)
                            readonly property var appInfo: root.appRegistry ? root.appRegistry.byId(winAppId) : null

                            width: 210
                            height: 160
                            chamferTL: false
                            chamferTR: true
                            chamferBL: false
                            chamferBR: false
                            chamferSize: Theme.chamferMd
                            fillColor: isOn ? Theme.chalkSurface : Theme.flintPlate
                            borderColor: isOn ? Theme.sparkAmber : Theme.hairlineOuter
                            borderWidth: Theme.borderWidth
                            cornerNotch: isOn
                            topSparkActive: isOn
                            sparkColor: Theme.sparkAmber

                            Column {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 8

                                RecessedWell {
                                    width: parent.width
                                    height: 108
                                    fillColor: Theme.flintWell
                                    clip: true

                                    ScreencopyView {
                                        id: thumb
                                        anchors.fill: parent
                                        captureSource: root.active ? swCard.waylandSource : null
                                        live: false
                                        visible: hasContent
                                    }

                                    AppIcon {
                                        visible: !thumb.hasContent
                                        anchors.centerIn: parent
                                        appId: swCard.winAppId
                                        label: swCard.winTitle
                                        iconSource: swCard.appInfo ? (swCard.appInfo.iconSource || "") : ""
                                        iconSize: 44
                                    }
                                }

                                Text {
                                    width: parent.width
                                    text: swCard.winTitle
                                    color: swCard.isOn ? Theme.inkOnChalk : Theme.chalkText
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(13)
                                    font.weight: swCard.isOn ? Font.DemiBold : Font.Medium
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                onClicked: function(mouse) {
                                    if (mouse.button === Qt.MiddleButton) {
                                        root.closeWindowAt(swCard.index);
                                    } else {
                                        root.selectedIndex = swCard.index;
                                        root.confirmSelection();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
