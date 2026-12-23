pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import "../core"
import "../core/AppLaunchModel.js" as AppLaunchModel
import "../core/SettingsModel.js" as SettingsModel
import "../core/Strings.js" as Strings
import "../compositor"
import "settings"

// Option D host: wraps FloatingWindow inside LazyLoader so Settings is a
// first-class XDG toplevel app window with zero idle RAM/scene-graph cost.
Scope {
    id: root

    property var audioService: null
    property var brightnessService: null
    property var extraDimOverlay: null
    property var nightlightService: null
    property var wallpaperService: null
    property var displayModeService: null
    property var networkService: null
    property var bluetoothService: null
    property var tailscaleService: null
    property var powerService: null
    property var chargeLimitService: null
    property var idleService: null
    property var sensorService: null
    property var oskAutoService: null
    property var gameModeService: null
    property var recorderService: null
    property var screenshotService: null
    property var caldavService: null
    property var customTileService: null
    property var dockController: null
    property var convergenceService: null
    property var notificationService: null
    property var appRegistry: null
    property var tabletWindowService: null
    property var slideOverService: null
    property var compositorAdapter: null

    readonly property string appId: "cc.attodao.PaleFlint.Settings"

    property bool openState: false
    readonly property bool active: openState
    property string activeCategory: SettingsModel.DEFAULT_CATEGORY
    property string highlightItemId: ""

    readonly property var _compositor: root.compositorAdapter || CompositorAdapter
    readonly property var serviceContext: ({
        audioService: root.audioService,
        brightnessService: root.brightnessService,
        extraDimOverlay: root.extraDimOverlay,
        nightlightService: root.nightlightService,
        wallpaperService: root.wallpaperService,
        displayModeService: root.displayModeService,
        networkService: root.networkService,
        bluetoothService: root.bluetoothService,
        tailscaleService: root.tailscaleService,
        powerService: root.powerService,
        chargeLimitService: root.chargeLimitService,
        idleService: root.idleService,
        sensorService: root.sensorService,
        oskAutoService: root.oskAutoService,
        gameModeService: root.gameModeService,
        recorderService: root.recorderService,
        screenshotService: root.screenshotService,
        caldavService: root.caldavService,
        customTileService: root.customTileService,
        dockController: root.dockController,
        convergenceService: root.convergenceService,
        notificationService: root.notificationService,
        appRegistry: root.appRegistry,
        tabletWindowService: root.tabletWindowService,
        slideOverService: root.slideOverService,
        compositorAdapter: root._compositor,
        screens: Quickshell.screens
    })

    function _focusExistingToplevel() {
        const comp = root._compositor;
        if (!comp) return false;
        const existing = AppLaunchModel.findMatchingToplevel(root.appId, comp.toplevels);
        if (!existing || !existing.address) return false;
        const addr = String(existing.address);

        if (root.tabletWindowService && typeof root.tabletWindowService.stashedAddressMap === "function") {
            const stashedMap = root.tabletWindowService.stashedAddressMap();
            if (stashedMap && stashedMap[addr]) {
                root.tabletWindowService.unstashWindow(addr);
            }
        }
        if (root.slideOverService
                && typeof root.slideOverService.hasAddress === "function"
                && root.slideOverService.hasAddress(addr)) {
            if (root.slideOverService.activeAddress !== addr) {
                root.slideOverService.attach(addr);
            } else if (!root.slideOverService.visible) {
                root.slideOverService.show();
            }
            return true;
        }

        const wsName = String(existing.workspaceName || (existing.workspace && existing.workspace.name) || "");
        const isSpecial = wsName.indexOf("special:") === 0
            || (typeof existing.workspaceId === "number" && existing.workspaceId < 0);
        const activeWsId = (comp.activeWorkspace && typeof comp.activeWorkspace.id === "number")
            ? comp.activeWorkspace.id
            : -1;
        if (!isSpecial
                && typeof existing.workspaceId === "number"
                && existing.workspaceId > 0
                && existing.workspaceId !== activeWsId) {
            comp.focusWorkspace(existing.workspaceId, true);
        }
        comp.focusToplevel(addr);
        return true;
    }

    function open(page) {
        const requested = String(page || "").trim().toLowerCase();
        if (requested.length > 0 && SettingsModel.isValidCategory(requested)) {
            root.activeCategory = requested;
            root.highlightItemId = "";
        }
        if (root.openState) {
            root._focusExistingToplevel();
            return true;
        }
        root.openState = true;
        return true;
    }

    function toggle(page) {
        const requested = String(page || "").trim().toLowerCase();
        if (root.openState) {
            if (requested.length > 0
                    && SettingsModel.isValidCategory(requested)
                    && requested !== root.activeCategory) {
                root.activeCategory = requested;
                root.highlightItemId = "";
                root._focusExistingToplevel();
                return true;
            }
            root.close();
            return false;
        }
        return root.open(page);
    }

    function close() {
        root.openState = false;
        root.highlightItemId = "";
    }

    LazyLoader {
        id: windowLoader
        active: root.openState

        FloatingWindow {
            id: settingsWin
            title: Strings.t("settingsWindowTitle", Config.locale)
            implicitWidth: 860
            implicitHeight: 600
            minimumSize: Qt.size(340, 460)
            color: Theme.flintBase

            property bool _seenVisible: false

            onClosed: {
                root.openState = false;
                root.highlightItemId = "";
            }

            onVisibleChanged: {
                if (visible) {
                    _seenVisible = true;
                } else if (_seenVisible) {
                    root.openState = false;
                    root.highlightItemId = "";
                }
            }

            SettingsView {
                id: settingsView
                anchors.fill: parent
                ctx: root.serviceContext
                activeCategory: root.activeCategory
                highlightItemId: root.highlightItemId
                onCategorySelected: function(categoryId) {
                    root.activeCategory = categoryId;
                }
                onHighlightCleared: {
                    root.highlightItemId = "";
                }
                onCloseRequested: root.close()
            }
        }
    }
}
