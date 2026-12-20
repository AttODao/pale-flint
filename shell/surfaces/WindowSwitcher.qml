pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../compositor"
import "../compositor/ToplevelModel.js" as ToplevelModel
import "../components"

// Desktop / Laptop MRU Alt-Tab Window Switcher HUD.
// Driven via IpcRouter switcher hold|next|prev|confirm with live ScreencopyView thumbnails.
PanelWindow {
    id: root

    property var appRegistry: null
    property bool active: false
    property int selectedIndex: 0
    property var mruOrder: []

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
    WlrLayershell.namespace: "pale-flint-switcher"
    color: "transparent"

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

    function close() {
        active = false;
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
        Keys.onReturnPressed: root.confirmSelection()
        Keys.onEnterPressed: root.confirmSelection()
        Keys.onRightPressed: root.handleAction("next")
        Keys.onLeftPressed: root.handleAction("prev")
        Keys.onTabPressed: root.handleAction("next")
        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Q || event.key === Qt.Key_Delete) {
                root.closeWindowAt(root.selectedIndex);
                event.accepted = true;
            }
        }

        Surface {
            anchors.centerIn: parent
            implicitWidth: Math.min(parent.width - 64, cardRow.implicitWidth + 32)
            implicitHeight: cardRow.implicitHeight + 32
            width: implicitWidth
            height: implicitHeight
            radius: 22
            elevation: "panel"

            Flickable {
                anchors.fill: parent
                anchors.margins: 16
                contentWidth: cardRow.implicitWidth
                clip: true

                Row {
                    id: cardRow
                    spacing: 12

                    Repeater {
                        model: root.orderedWindows

                        delegate: Rectangle {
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
                            radius: 14
                            color: isOn ? Theme.accent : Theme.surfaceTonal
                            border.width: 1
                            border.color: isOn ? Theme.focusRing : Theme.hairline

                            Column {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 8

                                Rectangle {
                                    width: parent.width
                                    height: 108
                                    radius: 9
                                    color: Theme.surfaceSolid
                                    clip: true

                                    ScreencopyView {
                                        id: thumb
                                        anchors.fill: parent
                                        captureSource: root.active ? swCard.waylandSource : null
                                        live: root.active && swCard.waylandSource !== null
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
                                    color: swCard.isOn ? Theme.accentFg : Theme.inkHi
                                    font.family: Theme.fontSans
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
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
