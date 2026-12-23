pragma Singleton
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "ConfigOverrideModel.js" as ConfigOverrideModel
import "GestureBindingsModel.js" as GestureBindings
import "ListUtil.js" as ListUtil
import "FileIO.js" as FileIO
import "Strings.js" as Strings

QtObject {
    id: root

    // Configurable paths (can be overridden by shell.qml from env vars or by tests).
    property string homeDir: ""
    property string configPath: ""
    property string statePath: ""
    property bool loaded: false
    property string systemLocale: ""
    property string configParseError: ""
    property string stateParseError: ""
    property bool chamferForceFallback: false
    property var stateWriter: null
    property bool _stateDirty: false

    readonly property var _defaultConfigTemplate: _buildDefaultConfig()

    // Raw merged data exposed as reactive QML properties.
    property var configData: defaultConfig()
    property var stateData: ({})
    property var mergedData: defaultConfig()

    // Convenience reactive top-level properties.
    readonly property string profile: String(mergedData.profile || "desktop")
    readonly property var shell: mergedData.shell || _defaultConfigTemplate.shell
    readonly property string locale: Strings.resolveLocale(
        (shell && shell.locale) ? shell.locale : "auto",
        systemLocale,
        ""
    )
    readonly property var convergence: mergedData.convergence || _defaultConfigTemplate.convergence
    readonly property var theme: mergedData.theme || _defaultConfigTemplate.theme
    readonly property var tablet: mergedData.tablet || _defaultConfigTemplate.tablet
    readonly property var bar: mergedData.bar || _defaultConfigTemplate.bar
    readonly property var quickSettings: mergedData.quickSettings || _defaultConfigTemplate.quickSettings
    readonly property var launcher: mergedData.launcher || _defaultConfigTemplate.launcher
    readonly property var monitors: mergedData.monitors || _defaultConfigTemplate.monitors
    readonly property var display: mergedData.display || _defaultConfigTemplate.display
    readonly property var audio: mergedData.audio || _defaultConfigTemplate.audio
    readonly property var dock: mergedData.dock || _defaultConfigTemplate.dock
    readonly property var notifications: mergedData.notifications || _defaultConfigTemplate.notifications
    readonly property var idle: mergedData.idle || _defaultConfigTemplate.idle
    readonly property var nightlight: mergedData.nightlight || _defaultConfigTemplate.nightlight
    readonly property var lockScreen: mergedData.lockScreen || _defaultConfigTemplate.lockScreen
    readonly property var greeter: mergedData.greeter || _defaultConfigTemplate.greeter
    readonly property var wallpaper: mergedData.wallpaper || _defaultConfigTemplate.wallpaper
    readonly property var integrations: mergedData.integrations || _defaultConfigTemplate.integrations
    readonly property var files: mergedData.files || _defaultConfigTemplate.files
    readonly property int settingOverrideCount: ConfigOverrideModel.listSettingOverrides(
        configData,
        _effectiveStateForOverrides()
    ).length

    signal reloaded()
    signal configFileReloaded()
    signal stateKeyChanged(string key)
    signal stateSaved(string path)

    function defaultConfig() {
        return deepMerge(_defaultConfigTemplate, {});
    }

    function _buildDefaultConfig() {
        return {
            profile: "desktop",
            shell: {
                locale: "auto",
                launchAppsAsSystemdServices: "auto"
            },
            convergence: {
                autoSwitch: true,
                tabletTargetMode: "windowed",
                override: "auto",
                keepTabletGestures: true
            },
            theme: {
                preset: "architectural-mineral",
                mode: "dark",
                syncFutaba: "auto",
                reducedMotion: false,
                blur: null,
                fonts: {
                    sans: "Noto Sans CJK JP",
                    mono: "Inconsolata Nerd Font Mono"
                },
                fontScale: 1.0,
                radiusStyle: "rounded",
                density: "comfortable",
                surfaceOpacity: 1.0,
                badgeStyle: "alert",
                customPalettePath: "",
                colorOverrides: {}
            },
            tablet: {
                displayMode: "fullscreen",
                defaultWindowMode: "maximized",
                legacyFreeformHeader: false,
                navBarMode: "gestures",
                homeScreenEnabled: true,
                muteHiddenApps: true,
                autoRotate: true,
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
                android: {
                    enable: false,
                    provider: "waydroid",
                    showAndroidBadge: true,
                    desktopDir: "",
                    unitName: "",
                    notificationAppPatterns: []
                },
                droidloom: {
                    enabled: false,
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
                    blockFullscreenGestures: true,
                    suppressTouchGestures: true,
                    doubleSwipeWindowMs: 2500,
                    suppressToasts: true
                },
                split: {
                    defaultRatio: 0.5,
                    presets: [0.33, 0.5, 0.67]
                },
                freeform: {
                    snapMargin: 16,
                    stashEdge: "right"
                },
                osk: {
                    backend: "auto",
                    futabaConfigured: false,
                    autoShow: true,
                    hideOnPhysicalKeyboard: true,
                    hideDelayMs: 250,
                    insetPx: 300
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
                    refreshPresets: [60, 90, 120, 144],
                    refreshRate: null,
                    battery60Hz: false
                },
                power: {
                    powerProfile: null,
                    chargeLimitEnable: true,
                    chargeLimitActive: false,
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
            audio: {
                overdrive: false
            },
            bar: {
                position: "top",
                height: null,
                clockFormat: "HH:mm",
                privacyIndicator: true,
                hideClockOnHome: false,
                tabletAlwaysVisible: false,
                tabletSlimHeight: 28,
                tabletHorizontalMargin: 20,
                tabletReserveSpace: true,
                hotCorners: Object.assign(GestureBindings.resolveHotCorners(null), { delayMs: 150 }),
                modules: {
                    left: ["launcher", "workspaces", "windowTitle"],
                    center: ["clock"],
                    right: ["mpris", "recording", "tailscale", "tray", "privacy", "notifications", "systemCluster", "power"]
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
                layout: "auto",
                tiles: [],
                hiddenTiles: [],
                customTiles: {}
            },
            launcher: {
                customCommands: {},
                snippets: []
            },
            monitors: {},
            dock: {
                enabled: true,
                pinnedApps: [],
                autoHide: false,
                smartAutoHide: false,
                reserveSpace: false,
                hideMissingPinned: true,
                peekTimeoutMs: 5000,
                showRecentsDivider: true,
                maxRecentApps: 3,
                showAppLibraryButton: true
            },
            notifications: {
                dnd: false,
                wakeScreenOnLock: null,
                peekDurationSec: 6,
                chimeEnabled: null,
                chimeSoundPath: ""
            },
            idle: {
                lockSeconds: 600,
                dpmsSeconds: 660,
                suspendSeconds: 0,
                lockAfterSec: 600,
                screenOffAfterSec: 660,
                lockScreenOffAfterSec: null,
                suspendAfterSec: 0,
                respectInhibitors: true,
                suspendOnAc: true,
                lidStatePath: null
            },
            nightlight: {
                enabled: false,
                force: false,
                dayTemp: 6500,
                nightTemp: 4500,
                nightStart: "18:00",
                nightEnd: "06:00",
                disableOnHdr: true,
                backend: "auto"
            },
            lockScreen: {
                pamService: "pale-flint",
                keypadMode: "auto",
                enablePinPad: false,
                maxPinLength: 6,
                autoSubmitPin: false,
                twoStage: true,
                user: "",
                avatarPath: "",
                blurredDesktop: false,
                showMedia: true,
                showNotifications: true,
                hideNotificationContent: true,
                isolatedProcess: true
            },
            greeter: {
                output: "",
                defaultUser: "",
                defaultSession: "Hyprland (pale-flint)",
                stateFile: "/var/lib/pale-flint-greeter/last-session.json",
                avatarPath: "",
                sessionDirs: [],
                screenOffAfterSec: null,
                suspendAfterSec: null,
                suspendOnAc: true
            },
            wallpaper: {
                mode: "external",
                path: ""
            },
            integrations: {
                inhibitors: {
                    enabled: true
                },
                attosJobs: {
                    enabled: false,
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
                    enabled: false,
                    pollIntervalSec: 10
                },
                recorder: {
                    enabled: false,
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
            },
            files: {
                opencloud: {
                    serverUrl: "",
                    syncMode: "virtual",
                    cacheLimitMiB: 8192
                },
                sync: {
                    enable: false,
                    intervalSec: 30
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
                    if (ListUtil.isListLike(base[k])) {
                        out[k] = ListUtil.toArray(base[k]);
                    } else if (base[k] && typeof base[k] === "object") {
                        out[k] = deepMerge(base[k], {});
                    } else {
                        out[k] = base[k];
                    }
                }
            }
        }
        if (overlay && typeof overlay === "object") {
            for (k in overlay) {
                if (!Object.prototype.hasOwnProperty.call(overlay, k)) continue;
                const val = overlay[k];
                if (ListUtil.isListLike(val)) {
                    out[k] = ListUtil.toArray(val);
                } else if (val && typeof val === "object"
                        && out[k] && typeof out[k] === "object" && !ListUtil.isListLike(out[k])) {
                    out[k] = deepMerge(out[k], val);
                } else if (val !== undefined) {
                    out[k] = val;
                }
            }
        }
        return out;
    }

    function _normalizeLegacyTabletRotation(raw) {
        if (!raw || typeof raw !== "object" || !raw.tablet || typeof raw.tablet !== "object") {
            return raw;
        }
        const tab = raw.tablet;
        if (tab.autoRotate === undefined && tab.rotationLocked !== undefined) {
            const out = deepMerge(raw, {});
            out.tablet.autoRotate = !tab.rotationLocked;
            delete out.tablet.rotationLocked;
            return out;
        }
        return raw;
    }

    function _normalizeThemePreset(raw) {
        if (!raw || typeof raw !== "object" || !raw.theme || typeof raw.theme !== "object") {
            return raw;
        }
        const th = raw.theme;
        const hasPreset = (th.preset !== undefined && th.preset !== null && String(th.preset).trim().length > 0);
        const hasPalette = (th.palette !== undefined && th.palette !== null && String(th.palette).trim().length > 0);
        if (!hasPreset && hasPalette) {
            const out = deepMerge(raw, {});
            out.theme.preset = String(th.palette).trim();
            return out;
        }
        return raw;
    }

    function _normalizeLoadedConfig(raw) {
        return _normalizeThemePreset(_normalizeLegacyTabletRotation(raw));
    }

    function _readJsonResult(path) {
        return FileIO.readJsonResult(path);
    }

    function _readJsonFile(path) {
        return FileIO.readJson(path);
    }

    function _writeJsonFile(path, obj) {
        try {
            const payload = JSON.stringify(obj, null, 2) + "\n";
            if (typeof stateWriter === "function") {
                return !!stateWriter(path, payload);
            }
            return FileIO.writeText(path, payload);
        } catch (e) {
            console.error("pale-flint: Failed to serialize " + path + ": " + e);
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
        var cfgRes = _readJsonResult(configPath);
        var stateRes = _readJsonResult(statePath);
        var loadedCfg = null;
        if (!cfgRes.ok) {
            configParseError = "Failed to parse " + configPath + ": " + cfgRes.error;
            console.error("pale-flint: " + configParseError);
        } else if (cfgRes.exists && (!cfgRes.data || typeof cfgRes.data !== "object" || ListUtil.isListLike(cfgRes.data))) {
            configParseError = "Failed to parse " + configPath + ": expected top-level JSON object";
            console.error("pale-flint: " + configParseError);
        } else {
            configParseError = "";
            loadedCfg = _normalizeLoadedConfig(cfgRes.data);
        }

        var loadedState = null;
        if (!stateRes.ok) {
            stateParseError = "Failed to parse " + statePath + ": " + stateRes.error;
            console.error("pale-flint: " + stateParseError);
        } else if (stateRes.exists && (!stateRes.data || typeof stateRes.data !== "object" || ListUtil.isListLike(stateRes.data))) {
            stateParseError = "Failed to parse " + statePath + ": expected top-level JSON object";
            console.error("pale-flint: " + stateParseError);
        } else {
            stateParseError = "";
            loadedState = _normalizeLegacyTabletRotation(stateRes.data);
        }

        configData = deepMerge(_defaultConfigTemplate, loadedCfg || {});
        stateData = loadedState || {};
        mergedData = deepMerge(configData, stateData);
        loaded = true;
        configFileReloaded();
        reloaded();
    }

    function resetToDefaults() {
        _saveStateTimer.stop();
        _stateDirty = false;
        configParseError = "";
        stateParseError = "";
        configData = defaultConfig();
        stateData = {};
        mergedData = defaultConfig();
        loaded = true;
        configFileReloaded();
        reloaded();
    }

    property Timer _saveStateTimer: Timer {
        interval: 80
        repeat: false
        onTriggered: root.saveStateNow()
    }

    function saveStateNow() {
        _saveStateTimer.stop();
        if (statePath && statePath.length > 0) {
            _stateDirty = false;
            if (_writeJsonFile(statePath, stateData)) {
                stateSaved(statePath);
            }
        } else {
            _stateDirty = false;
        }
    }

    function saveState() {
        if (statePath && statePath.length > 0) {
            _stateDirty = true;
            _saveStateTimer.restart();
        }
    }

    Component.onDestruction: {
        if (_saveStateTimer.running || _stateDirty) {
            saveStateNow();
        }
    }

    // Apply a runtime override ONLY to stateData (never mutating config.json).
    function setStateValue(dottedKey, value) {
        var effectiveKey = String(dottedKey || "");
        var effectiveValue = value;
        var clearLegacyRotationLocked = false;
        if (effectiveKey === "tablet.rotationLocked") {
            effectiveKey = "tablet.autoRotate";
            effectiveValue = !value;
            clearLegacyRotationLocked = true;
        } else if (effectiveKey === "tablet.autoRotate") {
            clearLegacyRotationLocked = true;
        }

        var parts = effectiveKey.split(".");
        var patch = {};
        var cur = patch;
        for (let i = 0; i < parts.length - 1; i++) {
            cur[parts[i]] = {};
            cur = cur[parts[i]];
        }
        cur[parts[parts.length - 1]] = effectiveValue;

        var nextState = deepMerge(stateData, patch);
        if (clearLegacyRotationLocked && nextState.tablet && typeof nextState.tablet === "object") {
            delete nextState.tablet.rotationLocked;
        }
        stateData = nextState;
        mergedData = deepMerge(configData, stateData);
        saveState();
        stateKeyChanged(effectiveKey);
        reloaded();
    }

    function _effectiveStateForOverrides() {
        if (stateData && typeof stateData === "object"
                && stateData.tablet && typeof stateData.tablet === "object"
                && stateData.tablet.autoRotate === undefined
                && stateData.tablet.rotationLocked !== undefined) {
            return _normalizeLegacyTabletRotation(stateData);
        }
        return stateData;
    }

    function _effectiveConfigForOverrides() {
        if (configData && typeof configData === "object"
                && configData.dock && typeof configData.dock === "object"
                && configData.dock.pinned === undefined
                && configData.dock.pinnedApps !== undefined) {
            const out = deepMerge(configData, {});
            out.dock.pinned = ListUtil.toArray(configData.dock.pinnedApps);
            return out;
        }
        return configData;
    }

    function hasStateOverride(dottedKey) {
        var effectiveKey = String(dottedKey || "").trim();
        if (effectiveKey === "tablet.rotationLocked") {
            effectiveKey = "tablet.autoRotate";
        }
        const cfg = (effectiveKey === "dock.pinned") ? _effectiveConfigForOverrides() : configData;
        return ConfigOverrideModel.hasStateOverride(cfg, _effectiveStateForOverrides(), effectiveKey);
    }

    function nixBaseValue(dottedKey) {
        var effectiveKey = String(dottedKey || "").trim();
        if (effectiveKey === "tablet.rotationLocked") {
            const baseRotate = ConfigOverrideModel.nixBaseValue(configData, "tablet.autoRotate");
            return (baseRotate === undefined) ? undefined : !baseRotate;
        }
        const cfg = (effectiveKey === "dock.pinned") ? _effectiveConfigForOverrides() : configData;
        return ConfigOverrideModel.nixBaseValue(cfg, effectiveKey);
    }

    function clearStateValue(dottedKey) {
        var effectiveKey = String(dottedKey || "").trim();
        if (!effectiveKey) return false;
        var clearLegacyRotationLocked = false;
        if (effectiveKey === "tablet.rotationLocked") {
            effectiveKey = "tablet.autoRotate";
            clearLegacyRotationLocked = true;
        } else if (effectiveKey === "tablet.autoRotate") {
            clearLegacyRotationLocked = true;
        }

        var nextState = ConfigOverrideModel.clearPath(stateData, effectiveKey);
        if (clearLegacyRotationLocked) {
            nextState = ConfigOverrideModel.clearPath(nextState, "tablet.rotationLocked");
        }
        if (ConfigOverrideModel.deepEqual(stateData, nextState)) {
            return false;
        }
        stateData = nextState;
        mergedData = deepMerge(configData, stateData);
        saveState();
        stateKeyChanged(effectiveKey);
        reloaded();
        return true;
    }

    function clearStatePrefix(prefix) {
        var effectivePrefix = String(prefix || "").trim();
        if (!effectivePrefix) return false;
        var clearLegacyRotationLocked = false;
        if (effectivePrefix === "tablet.rotationLocked") {
            effectivePrefix = "tablet.autoRotate";
            clearLegacyRotationLocked = true;
        } else if (effectivePrefix === "tablet.autoRotate") {
            clearLegacyRotationLocked = true;
        }

        var nextState = ConfigOverrideModel.clearPrefix(stateData, effectivePrefix);
        if (clearLegacyRotationLocked) {
            nextState = ConfigOverrideModel.clearPath(nextState, "tablet.rotationLocked");
        }
        if (ConfigOverrideModel.deepEqual(stateData, nextState)) {
            return false;
        }
        stateData = nextState;
        mergedData = deepMerge(configData, stateData);
        saveState();
        stateKeyChanged(effectivePrefix);
        reloaded();
        return true;
    }

    function listSettingOverrides() {
        return ConfigOverrideModel.listSettingOverrides(configData, _effectiveStateForOverrides());
    }

    function clearAllSettingOverrides() {
        var nextState = ConfigOverrideModel.clearAllSettingOverrides(stateData);
        if (ConfigOverrideModel.deepEqual(stateData, nextState)) {
            return false;
        }
        stateData = nextState;
        mergedData = deepMerge(configData, stateData);
        saveState();
        stateKeyChanged("*");
        reloaded();
        return true;
    }

    // Apply an in-memory declarative config object (useful for tests & hot reload).
    function loadConfigObject(obj) {
        configParseError = "";
        var normalized = _normalizeLoadedConfig(obj || {});
        configData = deepMerge(_defaultConfigTemplate, normalized || {});
        mergedData = deepMerge(configData, stateData);
        loaded = true;
        configFileReloaded();
        reloaded();
    }
}
