pragma Singleton

import QtQuick
import "GestureBindingsModel.js" as GestureBindings

QtObject {
    id: root

    // Configurable paths (can be overridden by shell.qml from env vars or by tests).
    property string homeDir: ""
    property string configPath: ""
    property string statePath: ""
    property bool loaded: false

    // Raw merged data exposed as reactive QML properties.
    property var configData: defaultConfig()
    property var stateData: ({})
    property var mergedData: defaultConfig()

    // Convenience reactive top-level properties.
    readonly property string profile: String(mergedData.profile || "desktop")
    readonly property var shell: mergedData.shell || defaultConfig().shell
    readonly property var convergence: mergedData.convergence || defaultConfig().convergence
    readonly property var theme: mergedData.theme || defaultConfig().theme
    readonly property var tablet: mergedData.tablet || defaultConfig().tablet
    readonly property var bar: mergedData.bar || defaultConfig().bar
    readonly property var quickSettings: mergedData.quickSettings || defaultConfig().quickSettings
    readonly property var launcher: mergedData.launcher || defaultConfig().launcher
    readonly property var monitors: mergedData.monitors || defaultConfig().monitors
    readonly property var display: mergedData.display || defaultConfig().display
    readonly property var dock: mergedData.dock || defaultConfig().dock
    readonly property var idle: mergedData.idle || defaultConfig().idle
    readonly property var nightlight: mergedData.nightlight || defaultConfig().nightlight
    readonly property var lockScreen: mergedData.lockScreen || defaultConfig().lockScreen
    readonly property var greeter: mergedData.greeter || defaultConfig().greeter
    readonly property var wallpaper: mergedData.wallpaper || defaultConfig().wallpaper
    readonly property var integrations: mergedData.integrations || defaultConfig().integrations

    signal reloaded()
    signal stateSaved(string path)

    function defaultConfig() {
        return {
            profile: "desktop",
            shell: {
                launchAppsAsSystemdServices: "auto"
            },
            convergence: {
                autoSwitch: true,
                override: "auto",
                keepTabletGestures: true
            },
            theme: {
                preset: "monochrome",
                mode: "dark",
                syncFutaba: true,
                reducedMotion: false,
                blur: null,
                fonts: {
                    sans: "Noto Sans CJK JP",
                    mono: "Inconsolata Nerd Font Mono"
                },
                fontScale: 1.0,
                radiusStyle: "rounded",
                density: "comfortable",
                surfaceOpacity: 0.92,
                customPalettePath: "",
                colorOverrides: {}
            },
            tablet: {
                displayMode: "fullscreen",
                defaultWindowMode: "maximized",
                navBarMode: "gestures",
                homeScreenEnabled: true,
                muteHiddenApps: true,
                autoRotate: true,
                rotationLocked: false,
                homeWorkspaceId: 1,
                homeWidgets: [
                    "clock",
                    "calendar",
                    "mpris"
                ],
                homeGrid: {
                    columnsLandscape: 6,
                    columnsPortrait: 4
                },
                floatingClassPatterns: [
                    "polkit",
                    "xdg-desktop-portal",
                    "nm-connection-editor",
                    "pinentry",
                    "pavucontrol",
                    "blueman",
                    "picture-in-picture",
                    "pip"
                ],
                droidloom: {
                    enabled: true,
                    showAndroidBadge: true,
                    desktopDir: "",
                    unitName: "droidloom.service",
                    notificationAppPatterns: [
                        "droidloom",
                        "android"
                    ]
                },
                quickSwitch: {
                    enable: true,
                    swipeThresholdPx: 48
                },
                gameMode: {
                    enable: true,
                    autoAppPatterns: [
                        "arcaea",
                        "genshin",
                        "starrail",
                        "honkers",
                        "steam_app_",
                        "gamescope"
                    ],
                    autoOnFullscreen: false,
                    desktopAutoEnable: false,
                    requireDoubleSwipe: true,
                    doubleSwipeWindowMs: 2500,
                    suppressToasts: true
                },
                split: {
                    defaultRatio: 0.5,
                    presets: [0.5, 0.65, 0.35]
                },
                freeform: {
                    snapMargin: 16,
                    stashEdge: "right"
                },
                osk: {
                    autoShow: true,
                    hideOnPhysicalKeyboard: true,
                    hideDelayMs: 250
                },
                slideOver: {
                    enable: true,
                    edge: "right",
                    widthRatio: 0.28,
                    minWidth: 340,
                    maxWidth: 440,
                    margin: 16
                },
                display: {
                    refreshControl: true,
                    refreshPresets: [60, 90, 120, 144]
                },
                power: {
                    chargeLimitEnable: true,
                    chargeLimitPercent: 80,
                    sysfsPath: ""
                },
                snapPreview: {
                    enable: true,
                    durationMs: 420
                },
                gestures: GestureBindings.resolveTabletGestures(null)
            },
            display: {
                extraDim: {
                    enable: false,
                    intensity: 0.35
                }
            },
            bar: {
                position: "top",
                height: 36,
                clockFormat: "HH:mm",
                privacyIndicator: true,
                hideClockOnHome: true,
                hotCorners: Object.assign(GestureBindings.resolveHotCorners(null), { delayMs: 150 }),
                modules: {
                    left: ["launcher", "workspaces", "windowTitle"],
                    center: ["clock"],
                    right: ["attosJobs", "mpris", "recording", "tailscale", "tray", "privacy", "notifications", "systemCluster", "power"]
                },
                sysmon: {
                    intervalMs: 3000,
                    showCpu: true,
                    showMemory: true,
                    showTemp: true,
                    thermalZone: ""
                },
                customModules: {}
            },
            quickSettings: {
                tiles: [],
                customTiles: {}
            },
            launcher: {
                customCommands: {},
                snippets: []
            },
            monitors: {},
            dock: {
                enabled: true,
                pinnedApps: [
                    "footclient",
                    "yazi",
                    "dev.zed.Zed",
                    "com.nousresearch.hermes",
                    "md.obsidian.Obsidian",
                    "floorp",
                    "thunderbird"
                ],
                autoHide: false,
                smartAutoHide: false,
                reserveSpace: false,
                hideMissingPinned: false,
                peekTimeoutMs: 4500
            },
            notifications: {
                dnd: false
            },
            idle: {
                lockSeconds: 600,
                dpmsSeconds: 660,
                suspendSeconds: 0,
                lockAfterSec: 600,
                screenOffAfterSec: 660,
                lockScreenOffAfterSec: null,
                suspendAfterSec: 0,
                respectInhibitors: true
            },
            nightlight: {
                enabled: false,
                dayTemp: 6500,
                nightTemp: 4500,
                disableOnHdr: true,
                backend: "auto"
            },
            lockScreen: {
                pamService: "login",
                keypadMode: "auto",
                user: "",
                avatarPath: "",
                blurredDesktop: false,
                showMedia: true,
                showNotifications: true,
                hideNotificationContent: true
            },
            greeter: {
                output: "",
                defaultUser: "",
                defaultSession: "Hyprland (pale-flint)",
                stateFile: "/var/lib/pale-flint-greeter/last-session.json",
                avatarPath: "",
                sessionDirs: [],
                screenOffAfterSec: null,
                suspendAfterSec: null
            },
            wallpaper: {
                mode: "external",
                path: ""
            },
            integrations: {
                attosJobs: {
                    enabled: true,
                    statusFile: "/run/attos-jobs/status.json",
                    pollIntervalMs: 2500,
                    loginGraceSec: 20,
                    cliCommand: "attos-jobs"
                },
                caldav: {
                    enabled: false,
                    pollIntervalSec: 300,
                    sources: []
                },
                tailscale: {
                    enabled: true,
                    pollIntervalSec: 10
                },
                recorder: {
                    enabled: true,
                    source: "focused",
                    codec: "hevc",
                    directory: ""
                },
                systemdUnits: {
                    enabled: true
                },
                screenshot: {
                    directory: "",
                    annotator: "auto",
                    previewToast: true,
                    previewAutoHideMs: 6000
                },
                quickNote: {
                    enable: true,
                    filePath: "",
                    autoSaveMs: 800
                }
            }
        };
    }

    function deepMerge(base, overlay) {
        var out = {};
        var k;
        if (base && typeof base === "object") {
            for (k in base) {
                if (Object.prototype.hasOwnProperty.call(base, k)) {
                    out[k] = (base[k] && typeof base[k] === "object" && !Array.isArray(base[k]))
                        ? deepMerge(base[k], {})
                        : base[k];
                }
            }
        }
        if (overlay && typeof overlay === "object") {
            for (k in overlay) {
                if (!Object.prototype.hasOwnProperty.call(overlay, k)) continue;
                const val = overlay[k];
                if (val && typeof val === "object" && !Array.isArray(val)
                        && out[k] && typeof out[k] === "object" && !Array.isArray(out[k])) {
                    out[k] = deepMerge(out[k], val);
                } else if (val !== undefined) {
                    out[k] = val;
                }
            }
        }
        return out;
    }

    function _readJsonFile(path) {
        if (!path || path.length === 0) return null;
        try {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", path.indexOf("file://") === 0 ? path : ("file://" + path), false);
            xhr.send();
            if (xhr.status === 0 || xhr.status === 200) {
                if (xhr.responseText && xhr.responseText.trim().length > 0) {
                    return JSON.parse(xhr.responseText);
                }
            }
        } catch (e) {
            // Missing or unreadable optional config/state file falls back to defaults.
        }
        return null;
    }

    function _writeJsonFile(path, obj) {
        if (!path || path.length === 0) return false;
        try {
            const xhr = new XMLHttpRequest();
            xhr.open("PUT", path.indexOf("file://") === 0 ? path : ("file://" + path), false);
            xhr.send(JSON.stringify(obj, null, 2) + "\n");
            return true;
        } catch (e) {
            return false;
        }
    }

    function expandHome(path) {
        var s = String(path || "").trim();
        if (!s) return "";
        if (s === "~") return homeDir || s;
        if (s.indexOf("~/") === 0 && homeDir) {
            return homeDir + s.slice(1);
        }
        return s;
    }

    function configurePaths(cfgPath, stPath) {
        configPath = cfgPath || "";
        statePath = stPath || "";
        reload();
    }

    function reload() {
        var loadedCfg = _readJsonFile(configPath);
        var loadedState = _readJsonFile(statePath);
        configData = deepMerge(defaultConfig(), loadedCfg || {});
        stateData = loadedState || {};
        mergedData = deepMerge(configData, stateData);
        loaded = true;
        reloaded();
    }

    function resetToDefaults() {
        configData = defaultConfig();
        stateData = {};
        mergedData = defaultConfig();
        loaded = true;
        reloaded();
    }

    property Timer _saveStateTimer: Timer {
        interval: 150
        repeat: false
        onTriggered: root.saveStateNow()
    }

    function saveStateNow() {
        _saveStateTimer.stop();
        if (statePath && statePath.length > 0) {
            if (_writeJsonFile(statePath, stateData)) {
                stateSaved(statePath);
            }
        }
    }

    function saveState() {
        if (statePath && statePath.length > 0) {
            _saveStateTimer.restart();
        }
    }

    // Apply a runtime override ONLY to stateData (never mutating config.json).
    function setStateValue(dottedKey, value) {
        var parts = dottedKey.split(".");
        var patch = {};
        var cur = patch;
        for (let i = 0; i < parts.length - 1; i++) {
            cur[parts[i]] = {};
            cur = cur[parts[i]];
        }
        cur[parts[parts.length - 1]] = value;

        stateData = deepMerge(stateData, patch);
        mergedData = deepMerge(configData, stateData);
        saveState();
        reloaded();
    }

    // Apply an in-memory declarative config object (useful for tests & hot reload).
    function loadConfigObject(obj) {
        configData = deepMerge(defaultConfig(), obj || {});
        mergedData = deepMerge(configData, stateData);
        loaded = true;
        reloaded();
    }
}
