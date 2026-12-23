// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls
import PaleFlint.Native 1.0
import core 1.0
import surfaces.settings 1.0

ApplicationWindow {
    id: win

    property string activeCategory: {
        const init = String(AppHost.initialArg || "").trim().toLowerCase();
        return (init.length > 0 && SettingsModel.isValidCategory(init))
            ? init
            : SettingsModel.DEFAULT_CATEGORY;
    }
    property string highlightItemId: ""

    title: Strings.t("settingsWindowTitle", Config.locale)
    width: 860
    height: 600
    minimumWidth: 340
    minimumHeight: 460
    color: Theme.flintBase
    visible: true

    Component.onCompleted: {
        const homeDir = AppHost.env("HOME") || "";
        Config.homeDir = homeDir;
        Config.systemLocale = AppHost.env("LC_ALL") || AppHost.env("LC_MESSAGES") || AppHost.env("LANG") || "";
        Config.chamferForceFallback = AppHost.env("PALE_FLINT_CHAMFER_FALLBACK") === "1";

        const xdgConfig = AppHost.env("XDG_CONFIG_HOME") || (homeDir ? (homeDir + "/.config") : "");
        const xdgState = AppHost.env("XDG_STATE_HOME") || (homeDir ? (homeDir + "/.local/state") : "");
        const cfgPath = AppHost.env("PALE_FLINT_CONFIG")
            || (xdgConfig ? (xdgConfig + "/pale-flint/config.json") : "");
        const stPath = AppHost.env("PALE_FLINT_STATE")
            || (xdgState ? (xdgState + "/pale-flint/state.json") : "");

        Config.stateWriter = function(path, payload) {
            const ok = stateWatcher.writeTextAtomic(path, payload, true);
            if (ok) {
                AppHost.sendShellIpc("config", "reload", []);
            }
            return ok;
        };
        Config.configurePaths(cfgPath, stPath);
    }

    onClosing: function() {
        AppHost.quit();
    }

    function _applyPage(page) {
        const p = String(page || "").trim().toLowerCase();
        if (p.length > 0 && SettingsModel.isValidCategory(p)) {
            win.activeCategory = p;
            win.highlightItemId = "";
        }
    }

    ConfigFileWatcher {
        id: configWatcher
        path: Config.configPath
        onFileChanged: Config.reload()
    }

    ConfigFileWatcher {
        id: stateWatcher
        path: Config.statePath
        onFileChanged: Config.reload()
    }

    Connections {
        target: AppHost
        function onOpenRequested(arg) {
            win._applyPage(arg);
            win.visible = true;
            win.raise();
            win.requestActivate();
        }
        function onToggleRequested(arg) {
            const p = String(arg || "").trim().toLowerCase();
            if (p.length > 0 && SettingsModel.isValidCategory(p) && p !== win.activeCategory) {
                win._applyPage(p);
                win.visible = true;
                win.raise();
                win.requestActivate();
                return;
            }
            if (!win.visible || !win.active) {
                win.visible = true;
                win.raise();
                win.requestActivate();
            } else {
                AppHost.quit();
            }
        }
        function onCloseRequested() {
            AppHost.quit();
        }
    }

    SettingsView {
        id: settingsView
        anchors.fill: parent
        ctx: ({
            screens: Qt.application.screens
        })
        activeCategory: win.activeCategory
        highlightItemId: win.highlightItemId
        onCategorySelected: function(categoryId) {
            win.activeCategory = categoryId;
        }
        onHighlightCleared: {
            win.highlightItemId = "";
        }
        onCloseRequested: AppHost.quit()
    }
}
