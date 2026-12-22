pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell.Wayland
import "../core"
import "../core/RecentsLayoutModel.js" as RecentsLayoutModel
import "../compositor"
import "../compositor/ToplevelModel.js" as ToplevelModel
import "../components"

// Tablet Recents Overview: iPadOS-style responsive App Switcher grid of live window cards
// using ScreencopyView (graceful fallback to AppIcon card on MockAdapter or no screencopy).
// Smooth open/close overlay transition, swipe-up-to-dismiss physics, matte mineral action strip.
// Respects Profile.navBarHeight.
OverlayPanelWindow {
    id: root

    property var appRegistry: null
    property var tabletWindowService: null
    property var slideOverService: null

    signal homeReturnRequested()

    panelNamespace: "pale-flint-recents"
    showScrim: false
    keepVisible: recentsContent.keepVisible
    onDismissRequested: root.close()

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

    readonly property var parkedWindows: RecentsLayoutModel.extractParkedWindows(CompositorAdapter.toplevels)

    readonly property bool isPortrait: CompositorAdapter.isPortrait(null)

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

    RecentsOverviewContent {
        id: recentsContent
        anchors.fill: parent
        active: root.active
        appRegistry: root.appRegistry
        tabletWindowService: root.tabletWindowService
        slideOverService: root.slideOverService
        windows: root.windows
        parkedWindows: root.parkedWindows
        isPortrait: root.isPortrait
        waylandToplevelLookup: root._findWaylandToplevel
        onCloseRequested: root.close()
        onHomeReturnRequested: root.homeReturnRequested()
    }
}
