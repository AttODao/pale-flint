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

    QtObject {
        id: nativeWallpaperService

        property int _cfgRev: 0
        readonly property string mode: (Config.wallpaper && Config.wallpaper.mode === "builtin")
            ? "builtin"
            : "external"
        readonly property string currentPath: WallpaperModel.normalizeLocalPath(
            (Config.wallpaper && Config.wallpaper.path) ? Config.wallpaper.path : "",
            Config.homeDir
        )
        readonly property string currentSourceUrl: WallpaperModel.toImageSourceUrl(
            nativeWallpaperService.currentPath,
            Config.homeDir
        )
        readonly property string nixDefaultPath: {
            void nativeWallpaperService._cfgRev;
            const base = Config.nixBaseValue("wallpaper.path");
            return WallpaperModel.normalizeLocalPath(base || "", Config.homeDir);
        }

        property var galleryItems: []
        property var _lastScannedPaths: []
        property bool scanning: false
        property bool picking: false
        property string lastError: ""
        property int _scanRunId: -1
        property int _pickerRunId: -1
        property bool _rescanPending: false

        property ProcessRunner _runner: ProcessRunner {
            onFinished: function(runId, exitCode, stdoutText, stderrText) {
                if (runId === nativeWallpaperService._scanRunId) {
                    nativeWallpaperService._scanRunId = -1;
                    nativeWallpaperService.scanning = false;
                    if (exitCode === 0) {
                        const text = String(stdoutText || "").replace(/\r/g, "");
                        const lines = text.trim() ? text.split("\n") : [];
                        const parsed = [];
                        for (let i = 0; i < lines.length; i++) {
                            const p = lines[i].trim();
                            if (p.length > 0) parsed.push(p);
                        }
                        nativeWallpaperService._lastScannedPaths = parsed;
                    }
                    nativeWallpaperService._rebuildGallery();
                    if (nativeWallpaperService._rescanPending) {
                        nativeWallpaperService._rescanPending = false;
                        nativeWallpaperService.scanGallery();
                    }
                } else if (runId === nativeWallpaperService._pickerRunId) {
                    nativeWallpaperService._pickerRunId = -1;
                    nativeWallpaperService.picking = false;
                    if (exitCode === 0) {
                        const lines = String(stdoutText || "").replace(/\r/g, "").split("\n");
                        let chosen = "";
                        for (let i = 0; i < lines.length; i++) {
                            if (lines[i].trim().length > 0) {
                                chosen = lines[i].trim();
                                break;
                            }
                        }
                        if (chosen.length > 0) {
                            nativeWallpaperService.setWallpaper(chosen);
                        }
                        nativeWallpaperService.lastError = "";
                    } else if (exitCode === 1) {
                        nativeWallpaperService.lastError = "";
                    } else {
                        const cleanErr = String(stderrText || "").trim();
                        nativeWallpaperService.lastError = cleanErr.length > 0
                            ? cleanErr
                            : ("Wallpaper picker failed (exit " + exitCode + ")");
                    }
                }
            }
        }

        property Connections _cfgConn: Connections {
            target: Config
            function onReloaded() {
                nativeWallpaperService._cfgRev++;
                nativeWallpaperService._rebuildGallery();
            }
        }

        Component.onCompleted: nativeWallpaperService._rebuildGallery()

        function _rebuildGallery() {
            nativeWallpaperService.galleryItems = WallpaperModel.mergeGalleryEntries(
                nativeWallpaperService._lastScannedPaths,
                nativeWallpaperService.currentPath,
                nativeWallpaperService.nixDefaultPath,
                Config.homeDir,
                WallpaperModel.MAX_GALLERY_ITEMS
            );
        }

        function scanGallery() {
            if (nativeWallpaperService._scanRunId > 0) {
                nativeWallpaperService._rescanPending = true;
                return false;
            }
            nativeWallpaperService.scanning = true;
            nativeWallpaperService._rescanPending = false;
            const home = String(Config.homeDir || "").trim();
            const scanScript =
                "home=\"$1\"; [ -n \"$home\" ] || exit 0; " +
                "set --; " +
                "for d in \"$home/Pictures/Wallpapers\" \"$home/Pictures\" \"$home/Downloads\"; do " +
                "  [ -d \"$d\" ] && set -- \"$@\" \"$d\"; " +
                "done; " +
                "[ \"$#\" -gt 0 ] || exit 0; " +
                "find \"$@\" -maxdepth 2 -type f \\( " +
                "  -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' " +
                "  -o -iname '*.svg' -o -iname '*.avif' -o -iname '*.bmp' " +
                "\\) -printf '%T@\\t%p\\n' 2>/dev/null " +
                "| sort -t \"$(printf '\\t')\" -k1,1nr " +
                "| head -n 96 " +
                "| cut -f2-";
            nativeWallpaperService._scanRunId = nativeWallpaperService._runner.start("sh", ["-c", scanScript, "sh", home]);
            return nativeWallpaperService._scanRunId > 0;
        }

        function pickFile() {
            if (nativeWallpaperService._pickerRunId > 0) return false;
            nativeWallpaperService.picking = true;
            nativeWallpaperService.lastError = "";
            nativeWallpaperService._pickerRunId = nativeWallpaperService._runner.start("pale-flint-pick-wallpaper", []);
            return nativeWallpaperService._pickerRunId > 0;
        }

        function setWallpaper(path) {
            const normalized = WallpaperModel.normalizeLocalPath(path, Config.homeDir);
            if (normalized.length === 0) return false;
            Config.setStateValue("wallpaper.path", normalized);
            if (Config.wallpaper && Config.wallpaper.mode !== "builtin") {
                Config.setStateValue("wallpaper.mode", "builtin");
            }
            nativeWallpaperService.lastError = "";
            nativeWallpaperService._rebuildGallery();
            if (!nativeWallpaperService._lastScannedPaths || nativeWallpaperService._lastScannedPaths.length === 0) {
                nativeWallpaperService.scanGallery();
            }
            return true;
        }

        function clearWallpaper() {
            Config.setStateValue("wallpaper.path", "");
            nativeWallpaperService.lastError = "";
            nativeWallpaperService._rebuildGallery();
        }

        function setMode(nextMode) {
            const m = String(nextMode || "").trim().toLowerCase();
            if (m !== "builtin" && m !== "external") return false;
            Config.setStateValue("wallpaper.mode", m);
            return true;
        }
    }

    SettingsView {
        id: settingsView
        anchors.fill: parent
        ctx: ({
            screens: Qt.application.screens,
            wallpaperService: nativeWallpaperService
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
