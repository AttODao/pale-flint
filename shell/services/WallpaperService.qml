// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/WallpaperModel.js" as WallpaperModel

// Wallpaper gallery scanner, native file picker wrapper, and state persistence service.
QtObject {
    id: root

    property int _cfgRev: 0

    readonly property string mode: (Config.wallpaper && Config.wallpaper.mode === "builtin")
        ? "builtin"
        : "external"
    readonly property string currentPath: WallpaperModel.normalizeLocalPath(
        (Config.wallpaper && Config.wallpaper.path) ? Config.wallpaper.path : "",
        Config.homeDir
    )
    readonly property string currentSourceUrl: WallpaperModel.toImageSourceUrl(
        root.currentPath,
        Config.homeDir
    )
    readonly property string nixDefaultPath: {
        void root._cfgRev;
        const base = Config.nixBaseValue("wallpaper.path");
        return WallpaperModel.normalizeLocalPath(base || "", Config.homeDir);
    }

    property var galleryItems: []
    property var _lastScannedPaths: []
    property bool scanning: false
    property bool picking: false
    property string lastError: ""
    property string _scanStdout: ""
    property string _pickerStdout: ""
    property string _pickerStderr: ""
    property bool _rescanPending: false

    Component.onCompleted: {
        root._rebuildGallery();
    }

    Component.onDestruction: {
        if (scanProc.running) scanProc.running = false;
        if (pickerProc.running) pickerProc.running = false;
    }

    function _rebuildGallery() {
        root.galleryItems = WallpaperModel.mergeGalleryEntries(
            root._lastScannedPaths,
            root.currentPath,
            root.nixDefaultPath,
            Config.homeDir,
            WallpaperModel.MAX_GALLERY_ITEMS
        );
    }

    function _parseScanOutput(raw) {
        const text = String(raw || "").replace(/\r/g, "");
        if (!text.trim()) return [];
        const lines = text.split("\n");
        const out = [];
        for (let i = 0; i < lines.length; i++) {
            const p = lines[i].trim();
            if (p.length > 0) out.push(p);
        }
        return out;
    }

    function scanGallery() {
        if (scanProc.running) {
            root._rescanPending = true;
            return false;
        }
        root.scanning = true;
        root._scanStdout = "";
        root._rescanPending = false;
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
        scanProc.command = ["sh", "-c", scanScript, "sh", home];
        scanProc.running = true;
        return true;
    }

    function pickFile() {
        if (pickerProc.running) {
            return false;
        }
        root.picking = true;
        root.lastError = "";
        root._pickerStdout = "";
        root._pickerStderr = "";
        pickerProc.command = ["pale-flint-pick-wallpaper"];
        pickerProc.running = true;
        return true;
    }

    function setWallpaper(path) {
        const normalized = WallpaperModel.normalizeLocalPath(path, Config.homeDir);
        if (normalized.length === 0) return false;
        Config.setStateValue("wallpaper.path", normalized);
        if (Config.wallpaper && Config.wallpaper.mode !== "builtin") {
            Config.setStateValue("wallpaper.mode", "builtin");
        }
        root.lastError = "";
        root._rebuildGallery();
        return true;
    }

    function clearWallpaper() {
        Config.setStateValue("wallpaper.path", "");
        root.lastError = "";
    }

    function setMode(nextMode) {
        const m = String(nextMode || "").trim().toLowerCase();
        if (m !== "builtin" && m !== "external") return false;
        Config.setStateValue("wallpaper.mode", m);
        return true;
    }

    property Connections _cfgConn: Connections {
        target: Config
        function onReloaded() {
            root._cfgRev++;
            root._rebuildGallery();
        }
    }

    property Process _scanProc: Process {
        id: scanProc
        objectName: "wallpaperScanProc"
        stdout: StdioCollector {
            id: scanStdoutCollector
            onStreamFinished: {
                root._scanStdout = String(text || "");
            }
        }
        onExited: function(code) {
            root.scanning = false;
            if (code === 0) {
                const raw = root._scanStdout.length > 0
                    ? root._scanStdout
                    : String(scanStdoutCollector.text || "");
                root._lastScannedPaths = root._parseScanOutput(raw);
            }
            root._rebuildGallery();
            if (root._rescanPending) {
                root._rescanPending = false;
                root.scanGallery();
            }
        }
    }

    property Process _pickerProc: Process {
        id: pickerProc
        objectName: "wallpaperPickerProc"
        stdout: StdioCollector {
            id: pickerStdoutCollector
            onStreamFinished: {
                root._pickerStdout = String(text || "");
            }
        }
        stderr: StdioCollector {
            id: pickerStderrCollector
            onStreamFinished: {
                root._pickerStderr = String(text || "");
            }
        }
        onExited: function(code) {
            root.picking = false;
            const outText = root._pickerStdout.length > 0
                ? root._pickerStdout
                : String(pickerStdoutCollector.text || "");
            const errText = root._pickerStderr.length > 0
                ? root._pickerStderr
                : String(pickerStderrCollector.text || "");
            if (code === 0) {
                const lines = outText.replace(/\r/g, "").split("\n");
                let chosen = "";
                for (let i = 0; i < lines.length; i++) {
                    if (lines[i].trim().length > 0) {
                        chosen = lines[i].trim();
                        break;
                    }
                }
                if (chosen.length > 0) {
                    root.setWallpaper(chosen);
                    if (!root._lastScannedPaths || root._lastScannedPaths.length === 0) {
                        root.scanGallery();
                    }
                }
                root.lastError = "";
            } else if (code === 1) {
                root.lastError = "";
            } else {
                const cleanErr = errText.trim();
                root.lastError = cleanErr.length > 0
                    ? cleanErr
                    : ("Wallpaper picker failed (exit " + code + ")");
            }
        }
    }
}
