pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../compositor"
import "../compositor/ToplevelModel.js" as ToplevelModel
import "../components"

// Tablet Recents Overview: iPadOS-style responsive App Switcher grid of live window cards
// using ScreencopyView (graceful fallback to AppIcon card on MockAdapter or no screencopy).
// Smooth open/close overlay transition, swipe-up-to-dismiss physics, floating glass action pill.
// Respects Profile.navBarHeight.
PanelWindow {
    id: root

    property var appRegistry: null
    property var tabletWindowService: null
    property var slideOverService: null
    property bool active: false

    signal homeReturnRequested()

    visible: root.active || recentsContent.keepVisible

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

    function _toList(val) {
        if (!val || typeof val === "string" || typeof val.length !== "number") return [];
        const out = [];
        for (let i = 0; i < val.length; i++) out.push(val[i]);
        return out;
    }

    readonly property var windows: {
        const list = _toList(CompositorAdapter.toplevels);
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

    RecentsOverviewContent {
        id: recentsContent
        anchors.fill: parent
        active: root.active
        appRegistry: root.appRegistry
        tabletWindowService: root.tabletWindowService
        slideOverService: root.slideOverService
        windows: root.windows
        isPortrait: root.isPortrait
        waylandToplevelLookup: root._findWaylandToplevel
        onCloseRequested: root.close()
        onHomeReturnRequested: root.homeReturnRequested()
    }
}
