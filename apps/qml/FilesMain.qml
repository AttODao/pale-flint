// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls
import PaleFlint.Native 1.0
import core 1.0
import surfaces.files 1.0

ApplicationWindow {
    id: win

    title: (AppHost.pickerMode && AppHost.pickerTitle.length > 0)
        ? AppHost.pickerTitle
        : Strings.t("files.windowTitle", Config.locale)
    property bool _picked: false
    width: Profile.isTablet ? 1180 : 1120
    height: Profile.isTablet ? 780 : 740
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
            return stateWatcher.writeTextAtomic(path, payload, true);
        };
        Config.configurePaths(cfgPath, stPath);

        const initPath = String(AppHost.initialArg || "").trim();
        if (initPath.length > 0) {
            filesSvc.initializeWithPath(initPath);
        } else {
            filesSvc.initializeDefault();
        }
    }

    onClosing: function() {
        if (AppHost.pickerMode) {
            if (!win._picked) {
                AppHost.cancelPick();
            }
        } else {
            AppHost.quit();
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

    DaemonBridge {
        id: daemonBridge
        subscribedTopics: ["files.job", "files.sync_state"]
    }

    NativeFilesService {
        id: filesSvc
        objectName: "nativeFilesService"
        active: true
        daemonBridge: daemonBridge
        stateIo: stateWatcher
    }

    Connections {
        target: AppHost
        function onOpenRequested(arg) {
            const p = String(arg || "").trim();
            if (p.length > 0) {
                filesSvc.navigateTo(p, true);
            }
            win.visible = true;
            win.raise();
            win.requestActivate();
        }
        function onToggleRequested(arg) {
            const p = String(arg || "").trim();
            if (p.length > 0 && p !== filesSvc.currentUri) {
                filesSvc.navigateTo(p, true);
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

    FilesAppView {
        id: filesView
        objectName: "filesAppView"
        anchors.fill: parent
        service: filesSvc
        pickerMode: AppHost.pickerMode
        pickerFilter: AppHost.pickerFilter
        pickerTitle: AppHost.pickerTitle
        onFilePicked: function(path) {
            win._picked = true;
            AppHost.finishPick(path);
        }
        onPickerCancelled: AppHost.cancelPick()
        onCloseRequested: {
            if (AppHost.pickerMode) {
                AppHost.cancelPick();
            } else {
                AppHost.quit();
            }
        }
    }
}
