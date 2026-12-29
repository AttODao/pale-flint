//@ pragma AppId cc.attodao.PaleFlint.Shell
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import "core"
import "core/QuickSwitchModel.js" as QuickSwitch
import "core/GestureBindingsModel.js" as GestureBindings
import "core/ExtraDimModel.js" as DimModel
import "core/SysmonModel.js" as SysmonModel
import "core/DisplayModeModel.js" as DisplayModeModel
import "core/HomeWorkspaceModel.js" as HomeWorkspaceModel
import "core/NotificationWakeModel.js" as NotificationWakeModel
import "core/DebugLayoutModel.js" as DebugLayoutModel
import "core/Strings.js" as Strings
import "compositor"
import "components"
import "services"
import "surfaces"

ShellRoot {
    id: root

    // Home is visible on tablet when HomeScreen is enabled and the home workspace itself is active and empty.
    readonly property bool isHomeVisible: {
        if (!Profile.homeScreenEnabled) return false;
        const ws = CompositorAdapter.activeWorkspace;
        const homeWs = (Config.tablet && typeof Config.tablet.homeWorkspaceId === "number")
            ? Config.tablet.homeWorkspaceId
            : 1;
        if (!ws || ws.id !== homeWs) return false;
        const wins = CompositorAdapter.toplevels;
        return !HomeWorkspaceModel.hasVisibleWindowOnWorkspace(wins, ws.id);
    }

    readonly property bool _needsEmptyWorkspaceHomeReturn: HomeWorkspaceModel.shouldAutoReturnHome({
        homeScreenEnabled: Profile.homeScreenEnabled,
        locked: lockScreen.locked,
        overlayActive: root.anyOverlayActive,
        appLaunching: appLaunchOverlay.active,
        splitPickerVisible: splitPartnerPicker.pickerVisible,
        settingsActive: settingsWindow.active,
        homeWorkspaceId: (Config.tablet && typeof Config.tablet.homeWorkspaceId === "number")
            ? Config.tablet.homeWorkspaceId
            : 1,
        activeWorkspaceId: (CompositorAdapter.activeWorkspace && typeof CompositorAdapter.activeWorkspace.id === "number")
            ? CompositorAdapter.activeWorkspace.id
            : -1,
        toplevels: CompositorAdapter.toplevels
    })

    on_NeedsEmptyWorkspaceHomeReturnChanged: {
        if (root._needsEmptyWorkspaceHomeReturn) {
            emptyWorkspaceHomeTimer.restart();
        } else {
            emptyWorkspaceHomeTimer.stop();
        }
    }

    Timer {
        id: emptyWorkspaceHomeTimer
        interval: 60
        repeat: false
        onTriggered: {
            if (root._needsEmptyWorkspaceHomeReturn) {
                root.performHomeShow();
            }
        }
    }

    // Active true-fullscreen (internal = 2) window suppresses non-critical notification toasts.
    readonly property bool activeWindowTrueFullscreen: !!(CompositorAdapter.activeToplevel
        && CompositorAdapter.activeToplevel.trueFullscreen)

    // Tracks display DPMS-off state for BackgroundAudioService muting.
    property bool dpmsOff: false

    // MRU window address order for bottom gesture pill quick app switching.
    property var mruOrder: []
    property var _pendingNotifRecords: []
    property bool _osdReady: false
    property string _pendingStatePath: ""
    property string _pendingStatePayload: ""
    property bool _hasPendingStateWrite: false

    function _launchStateWrite(path, payload) {
        if (!path || path.length === 0) return false;
        if (configStateWriteProc.running) {
            root._pendingStatePath = String(path);
            root._pendingStatePayload = String(payload);
            root._hasPendingStateWrite = true;
            return true;
        }
        configStateWriteProc.command = [
            "sh", "-c",
            "dir=$(dirname -- \"$1\") && mkdir -p -- \"$dir\" && tmp=$(mktemp \"$dir/.state.json.XXXXXX\") && { printf '%s' \"$2\" > \"$tmp\" && chmod 600 \"$tmp\" && mv -f -- \"$tmp\" \"$1\" || { rm -f -- \"$tmp\"; exit 1; }; }",
            "sh", String(path), String(payload)
        ];
        configStateWriteProc.running = true;
        return true;
    }

    function _effectiveLidStatePath() {
        const raw = (Config.idle && Config.idle.lidStatePath) ? String(Config.idle.lidStatePath).trim() : "";
        return raw;
    }

    function _dispatchNotificationWake(record, isLidClosed) {
        const notifCfg = Config.notifications || ({});
        const wakeOnLock = (typeof notifCfg.wakeScreenOnLock === "boolean")
            ? notifCfg.wakeScreenOnLock
            : Profile.isTablet;
        const chimeOn = (typeof notifCfg.chimeEnabled === "boolean")
            ? notifCfg.chimeEnabled
            : Profile.isTablet;
        const peekSec = (typeof notifCfg.peekDurationSec === "number")
            ? notifCfg.peekDurationSec
            : 6;
        const soundPath = notifCfg.chimeSoundPath ? String(notifCfg.chimeSoundPath).trim() : "";

        const decision = NotificationWakeModel.shouldWakeForNotification(record, {
            locked: lockScreen.locked,
            dpmsOff: root.dpmsOff,
            dnd: notificationSvc.dnd,
            lidClosed: isLidClosed,
            wakeScreenOnLock: wakeOnLock,
            peekDurationSec: peekSec,
            chimeEnabled: chimeOn,
            gameModeActive: gameModeSvc.active
        });

        if (decision.playChime && !notifyChimeProc.running) {
            notifyChimeProc.command = soundPath.length > 0
                ? ["pale-flint-notify-chime", soundPath]
                : ["pale-flint-notify-chime"];
            notifyChimeProc.running = true;
        }
        if (decision.wakeScreen) {
            lockScreen.prepareForNotificationPeek();
            idleSvc.startNotificationPeek(decision.peekSeconds);
        }
    }

    function _evaluatePendingNotifications(lidText) {
        const lidClosed = NotificationWakeModel.isLidClosedText(lidText);
        const queue = root._pendingNotifRecords.slice();
        root._pendingNotifRecords = [];
        for (let i = 0; i < queue.length; i++) {
            root._dispatchNotificationWake(queue[i], lidClosed);
        }
    }

    function _startLidStateRead() {
        const explicitPath = root._effectiveLidStatePath();
        if (explicitPath.length > 0) {
            lidStateProc.command = [
                "sh", "-c",
                "cat \"$1\" 2>/dev/null || printf 'open\\n'",
                "sh",
                explicitPath
            ];
        } else {
            lidStateProc.command = [
                "sh", "-c",
                "for f in /proc/acpi/button/lid/*/state; do [ -r \"$f\" ] || continue; cat \"$f\"; exit 0; done; printf 'open\\n'"
            ];
        }
        lidStateProc.running = true;
    }

    function _recordActiveMru() {
        const cur = CompositorAdapter.activeToplevel;
        if (!cur || !cur.address) return;
        root.mruOrder = QuickSwitch.recordFocus(root.mruOrder, String(cur.address));
    }

    Component.onCompleted: {
        const homeDir = Quickshell.env("HOME") || "";
        Config.homeDir = homeDir;
        Config.systemLocale = Quickshell.env("LC_ALL") || Quickshell.env("LC_MESSAGES") || Quickshell.env("LANG") || "";
        Config.chamferForceFallback = Quickshell.env("PALE_FLINT_CHAMFER_FALLBACK") === "1";
        const xdgConfig = Quickshell.env("XDG_CONFIG_HOME") || (homeDir ? (homeDir + "/.config") : "");
        const xdgState = Quickshell.env("XDG_STATE_HOME") || (homeDir ? (homeDir + "/.local/state") : "");

        const cfgPath = Quickshell.env("PALE_FLINT_CONFIG")
            || (xdgConfig ? (xdgConfig + "/pale-flint/config.json") : "");
        const stPath = Quickshell.env("PALE_FLINT_STATE")
            || (xdgState ? (xdgState + "/pale-flint/state.json") : "");
        Config.stateWriter = function(path, payload) {
            return root._launchStateWrite(path, payload);
        };
        Config.configurePaths(cfgPath, stPath);
        root._osdReady = true;

        const compBackend = Quickshell.env("PALE_FLINT_COMPOSITOR") || "hyprland";
        const adapter = CompositorAdapter.selectBackend(compBackend);
        if (compBackend === "mock" && adapter) {
            const fixturePath = Quickshell.env("PALE_FLINT_FIXTURE") || "";
            if (fixturePath.length > 0) {
                adapter.loadFixture(fixturePath);
            }
        }

        const futabaEnv = (Quickshell.env("PALE_FLINT_FUTABA_COLORS") || "").trim();
        const futabaPath = futabaEnv
            || (xdgConfig ? (xdgConfig + "/futaba/colors.conf") : "");
        futabaSync.explicitOutputOverride = futabaEnv.length > 0;
        futabaSync.outputPath = futabaPath;
        if (futabaPath.length > 0 && futabaEnv.length === 0) {
            futabaDirProbeProc.command = ["sh", "-c", "test -d \"$(dirname \"$1\")\"", "sh", futabaPath];
            futabaDirProbeProc.running = true;
        }

        const hyprSig = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "";
        if (hyprSig.length > 0 && !lockScreen.locked) {
            CompositorAdapter.queryMonitorsJson(function(ok, text) {
                if (ok && !lockScreen.locked && DisplayModeModel.isHyprlandSessionLocked(text)) {
                    console.log("pale-flint: detected active Hyprland session lock on startup; restoring LockScreen");
                    lockScreen.lock();
                }
            });
        }
    }

    Component.onDestruction: {
        if (Config._saveStateTimer.running || Config._stateDirty) {
            Config.saveStateNow();
        }
    }

    Process {
        id: configStateWriteProc
        onExited: function(code) {
            if (code !== 0) {
                console.error("pale-flint: failed to persist state.json (exit " + code + ")");
            }
            if (root._hasPendingStateWrite) {
                const nextPath = root._pendingStatePath;
                const nextPayload = root._pendingStatePayload;
                root._pendingStatePath = "";
                root._pendingStatePayload = "";
                root._hasPendingStateWrite = false;
                root._launchStateWrite(nextPath, nextPayload);
            }
        }
    }

    Process {
        id: atomicWriteProc
    }

    Process {
        id: futabaDirProbeProc
        onExited: function(code) {
            futabaSync.configDirExists = (code === 0);
        }
    }

    Process {
        id: lidStateProc
        stdout: StdioCollector {
            onStreamFinished: root._evaluatePendingNotifications(text)
        }
        onExited: function() {
            if (root._pendingNotifRecords.length > 0 && !lidStateProc.running) {
                root._startLidStateRead();
            }
        }
    }

    Process {
        id: notifyChimeProc
    }

    Process {
        id: sessionLogoutProc
    }

    FutabaSync {
        id: futabaSync
        futabaDetected: CompositorAdapter.futabaLoaded
        futabaConfigured: !!(Config.tablet && Config.tablet.osk && (
            Config.tablet.osk.backend === "futaba"
            || Config.tablet.osk.futabaConfigured === true
        ))
        atomicWriter: function(path, content) {
            if (!path || path.length === 0) return false;
            atomicWriteProc.command = [
                "sh", "-c",
                "mkdir -p \"$(dirname \"$1\")\" && tmp=$(mktemp \"$(dirname \"$1\")/.colors.XXXXXX\") && printf '%s' \"$2\" > \"$tmp\" && mv -f \"$tmp\" \"$1\"",
                "sh", path, content
            ];
            atomicWriteProc.running = true;
            return true;
        }
    }

    // ==================== CORE SERVICES ====================
    AudioService {
        id: audioSvc
        onOsdRequested: function(icon, label, value, muted, showBar) {
            osdOverlay.show(icon, label, value, muted, showBar);
        }
    }

    BrightnessService {
        id: brightnessSvc
        onOsdRequested: function(icon, label, value, muted, showBar) {
            osdOverlay.show(icon, label, value, muted, showBar);
        }
    }

    MprisService {
        id: mprisSvc
        onOsdRequested: function(icon, label, value, muted, showBar) {
            osdOverlay.show(icon, label, value, muted, showBar);
        }
    }

    DaemonClient {
        id: daemonClientSvc
        dpmsOff: root.dpmsOff
    }

    PowerService {
        id: powerSvc
    }

    SysmonService {
        id: sysmonSvc
        daemonClient: daemonClientSvc
        dpmsOff: root.dpmsOff
        active: (!Profile.isTablet && SysmonModel.isSysmonEnabledInBar(Config.bar))
            || (controlCenter.active && controlCenter.activeTab === "system")
    }

    NotificationService {
        id: notificationSvc
        fullscreenSuppress: root.activeWindowTrueFullscreen || gameModeSvc.suppressToasts
        onNotificationArrived: function(record) {
            if (!record || record.transient || notificationSvc.dnd) return;
            const notifCfg = Config.notifications || ({});
            const wakeOnLock = (typeof notifCfg.wakeScreenOnLock === "boolean")
                ? notifCfg.wakeScreenOnLock
                : Profile.isTablet;
            const chimeEnabled = (typeof notifCfg.chimeEnabled === "boolean")
                ? notifCfg.chimeEnabled
                : Profile.isTablet;
            const needsWakeCheck = lockScreen.locked && root.dpmsOff && wakeOnLock;
            if (!chimeEnabled && !needsWakeCheck) return;
            if (needsWakeCheck) {
                const q = root._pendingNotifRecords.slice();
                q.push(record);
                root._pendingNotifRecords = q;
                if (!lidStateProc.running) {
                    root._startLidStateRead();
                }
            } else {
                root._dispatchNotificationWake(record, false);
            }
        }
    }

    PolkitService {
        id: polkitSvc
    }

    AppRegistry {
        id: appRegistrySvc
        tabletWindowService: tabletWindowSvc
        slideOverService: slideOverSvc
    }

    SystemdService {
        id: systemdSvc
    }

    NetworkService {
        id: networkSvc
    }

    BluetoothService {
        id: bluetoothSvc
    }

    CustomBarModuleService {
        id: customBarModuleSvc
        dpmsOff: root.dpmsOff
    }

    CustomTileService {
        id: customTileSvc
        dpmsOff: root.dpmsOff
    }

    ClipboardService {
        id: clipboardSvc
        daemonClient: daemonClientSvc
    }

    TabletWindowService {
        id: tabletWindowSvc
        slideOverService: slideOverSvc
        oskAutoService: oskAutoSvc
        onSnapPreviewRequested: function(zone, ratio) {
            snapPreviewOverlay.showZone(zone, ratio, false);
        }
    }

    SensorService {
        id: sensorSvc
        daemonClient: daemonClientSvc
        suspended: lockScreen.locked || root.dpmsOff
    }

    ConvergenceService {
        id: convergenceSvc
        daemonClient: daemonClientSvc
        suspended: root.dpmsOff
    }

    DroidloomService {
        id: droidloomSvc
        daemonClient: daemonClientSvc
        suspended: root.dpmsOff
        appRegistry: appRegistrySvc
        notificationService: notificationSvc
    }

    GameModeService {
        id: gameModeSvc
        isHomeVisible: root.isHomeVisible
        onDoubleSwipeArmed: function(action, hintText) {
            osdOverlay.show("󰊗", hintText, 0, false, false);
        }
    }

    OskAutoService {
        id: oskAutoSvc
        daemonClient: daemonClientSvc
        dpmsOff: root.dpmsOff
        lockActive: lockScreen.locked
        suppressed: lockScreen.locked
            || recentsOverview.active
            || (root.isHomeVisible
                && !launcher.active
                && !quickSettingsShade.active
                && !quickNotePanel.active
                && !settingsWindow.active)
    }

    SlideOverService {
        id: slideOverSvc
        tabletWindowService: tabletWindowSvc
        oskAutoService: oskAutoSvc
        topBarInsetOverride: root.effectiveTopBarInset
    }

    QuickNoteService {
        id: quickNoteSvc
    }

    DisplayModeService {
        id: displayModeSvc
        powerService: powerSvc
    }

    ChargeLimitService {
        id: chargeLimitSvc
    }

    // ==================== WAVE 5 SERVICES ====================
    IdleService {
        id: idleSvc
        daemonClient: daemonClientSvc
        locked: lockScreen.locked
        acOnline: powerSvc.acOnline
        isCharging: powerSvc.isCharging || powerSvc.isFullyCharged
        inhibitorWindow: statusBarVariants.instances.length > 0 ? statusBarVariants.instances[0] : null
        onLockRequested: lockScreen.lock()
        onDpmsChanged: function(on) {
            root.dpmsOff = !on;
        }
    }

    BackgroundAudioService {
        id: backgroundAudioSvc
        isHomeVisible: root.isHomeVisible
        locked: lockScreen.locked
        recentsActive: recentsOverview.active
        dpmsOff: root.dpmsOff
        tabletWindowService: tabletWindowSvc
        droidloomService: droidloomSvc
        appRegistry: appRegistrySvc
    }

    NightlightService {
        id: nightlightSvc
    }

    WallpaperService {
        id: wallpaperSvc
    }

    AttosJobsService {
        id: attosJobsSvc
        daemonClient: daemonClientSvc
        dpmsOff: root.dpmsOff
        onAutoOpenRequested: {
            root.openOverlay("attos-jobs", "", true);
        }
    }

    CalDavService {
        id: calDavSvc
    }

    property int _clockCalAlarmToastId: -1

    ClockCalendarService {
        id: clockCalSvc
        daemonClient: daemonClientSvc
    }

    Connections {
        target: clockCalSvc
        function onFocusDndActiveChanged() {
            notificationSvc.setFocusDndLease(clockCalSvc.focusDndActive, clockCalSvc.focusRemainingSec);
        }
        function onFocusRemainingSecChanged() {
            if (notificationSvc.focusDndLease) {
                notificationSvc.focusDndRemainingSec = clockCalSvc.focusRemainingSec;
            }
        }
        function onRingingAlarmChanged() {
            if (!clockCalSvc.ringingAlarm && root._clockCalAlarmToastId > 0) {
                notificationSvc.dismissToast(root._clockCalAlarmToastId);
                root._clockCalAlarmToastId = -1;
            }
        }
        function onAlarmRingingAlert(info) {
            if (lockScreen.locked || !info) return;
            if (root._clockCalAlarmToastId > 0) {
                notificationSvc.dismissToast(root._clockCalAlarmToastId);
                root._clockCalAlarmToastId = -1;
            }
            const snoozeMin = (info.snoozeMin && Number(info.snoozeMin) > 0) ? Number(info.snoozeMin) : 9;
            const rec = notificationSvc.pushNotification({
                appName: Strings.t("clockCal.alarms.title", Config.locale),
                desktopEntry: "cc.attodao.PaleFlint.ClockCalendar",
                summary: Strings.t("clockCal.alarms.ringingTitle", Config.locale) + " · " + String(info.time || ""),
                body: String(info.label || ""),
                urgency: "critical",
                expireTimeoutMs: 0,
                actions: [
                    { identifier: "clock:alarm:snooze:" + String(info.id || ""), text: Strings.t("clockCal.alarms.snooze", Config.locale, { min: snoozeMin }) },
                    { identifier: "clock:alarm:dismiss:" + String(info.id || ""), text: Strings.t("clockCal.alarms.dismiss", Config.locale) }
                ]
            });
            if (rec && typeof rec.id === "number") {
                root._clockCalAlarmToastId = rec.id;
            }
        }
        function onAlarmMissedAlert(info) {
            if (!info) return;
            const dt = info.scheduledUtc > 0 ? new Date(Number(info.scheduledUtc) * 1000) : null;
            const timeStr = dt ? (clockCalPad2(dt.getHours()) + ":" + clockCalPad2(dt.getMinutes())) : "";
            notificationSvc.pushNotification({
                appName: Strings.t("clockCal.alarms.title", Config.locale),
                desktopEntry: "cc.attodao.PaleFlint.ClockCalendar",
                summary: Strings.t("clockCal.alarms.missedTitle", Config.locale, { time: timeStr }),
                body: String(info.label || Strings.t("clockCal.alarms.missedReasonSuspend", Config.locale)),
                urgency: "normal",
                actions: [
                    { identifier: "clock:open:alarms", text: Strings.t("clockCal.cal.openInApp", Config.locale) }
                ]
            });
        }
        function onTimerExpiredAlert(info) {
            if (!info) return;
            notificationSvc.pushNotification({
                appName: Strings.t("clockCal.timers.title", Config.locale),
                desktopEntry: "cc.attodao.PaleFlint.ClockCalendar",
                summary: Strings.t("clockCal.timers.ringing", Config.locale),
                body: String(info.label || ""),
                urgency: "critical",
                expireTimeoutMs: 30000,
                actions: [
                    { identifier: "clock:timer:add60s:" + String(info.id || ""), text: Strings.t("clockCal.timers.add60s", Config.locale) },
                    { identifier: "clock:timer:dismiss:" + String(info.id || ""), text: Strings.t("clockCal.alarms.dismiss", Config.locale) }
                ]
            });
        }
        function onReminderFiredAlert(info) {
            if (!info) return;
            const datePart = String(info.date || "");
            const bodyParts = [];
            if (info.startTime) bodyParts.push(String(info.startTime));
            if (info.location) bodyParts.push("@" + String(info.location));
            notificationSvc.pushNotification({
                appName: Strings.t("clockCal.nav.calendar", Config.locale),
                desktopEntry: "cc.attodao.PaleFlint.ClockCalendar",
                summary: String(info.summary || ""),
                body: bodyParts.join(" · "),
                urgency: "normal",
                actions: [
                    { identifier: "calendar:open:" + datePart, text: Strings.t("clockCal.cal.openInApp", Config.locale) }
                ]
            });
        }
    }

    function clockCalPad2(n) {
        const v = Math.floor(Math.max(0, Number(n) || 0));
        return v < 10 ? ("0" + v) : String(v);
    }

    Connections {
        target: notificationSvc
        function onActionInvoked(_notifId, actionId) {
            const act = String(actionId || "");
            if (act.indexOf("clock:alarm:snooze:") === 0) {
                clockCalSvc.snoozeAlarm(act.slice("clock:alarm:snooze:".length));
            } else if (act.indexOf("clock:alarm:dismiss:") === 0) {
                clockCalSvc.dismissAlarm(act.slice("clock:alarm:dismiss:".length));
            } else if (act.indexOf("clock:timer:add60s:") === 0) {
                clockCalSvc.addTimerMinute(act.slice("clock:timer:add60s:".length));
            } else if (act.indexOf("clock:timer:dismiss:") === 0) {
                clockCalSvc.dismissTimer(act.slice("clock:timer:dismiss:".length));
            } else if (act === "clock:open:alarms") {
                clockCalSvc.openApp("clock/alarms");
            } else if (act.indexOf("calendar:open:") === 0) {
                const dt = act.slice("calendar:open:".length);
                clockCalSvc.openApp(dt.length > 0 ? ("calendar/month?date=" + dt) : "calendar/month");
            }
        }
    }

    TailscaleService {
        id: tailscaleSvc
        daemonClient: daemonClientSvc
        suspended: root.dpmsOff
    }

    RecorderService {
        id: recorderSvc
    }

    ScreenshotService {
        id: screenshotSvc
    }

    Connections {
        target: convergenceSvc
        function onConvergenceChanged(hardwareAttached, effectiveProfile) {
            if (!root._osdReady || !Profile.isTabletDevice) return;
            const modeText = hardwareAttached
                ? (effectiveProfile === "laptop" ? "CONVERGED // LAPTOP" : "CONVERGED // WINDOWED")
                : (Profile.isTabletWindowed ? "TABLET // WINDOWED" : "TABLET // FULL");
            osdOverlay.show(hardwareAttached ? "󰌌" : "󰓶", modeText, 0, false, false);
        }
    }

    Connections {
        target: Profile
        function onTabletDisplayModeChanged() {
            if (!root._osdReady || !Profile.isTablet) return;
            const label = Profile.isTabletWindowed
                ? (Profile.isConverged ? "CONVERGED // WINDOWED" : "TABLET // WINDOWED")
                : "TABLET // FULL";
            osdOverlay.show(Profile.isTabletWindowed ? "󰕮" : "󰊓", label, 0, false, false);
        }
    }

    Connections {
        target: CompositorAdapter
        function onAdapterReady() {
            Profile.isPortrait = CompositorAdapter.isPortrait(null);
            root._recordActiveMru();
        }
        function onStateUpdated() {
            Profile.isPortrait = CompositorAdapter.isPortrait(null);
        }
        function onFocusedMonitorChanged() {
            Profile.isPortrait = CompositorAdapter.isPortrait(null);
        }
        function onActiveToplevelChanged() {
            root._recordActiveMru();
        }
        function onToplevelOpened(toplevel) {
            appLaunchOverlay.handleToplevelOpened(toplevel);
        }
    }

    Connections {
        target: appRegistrySvc
        function onAppLaunchStarted(appInfo) {
            appLaunchOverlay.showLaunch(appInfo);
        }
        function onSettingsLaunchRequested(page) {
            root._dispatchSettingsAction("open", page || "");
        }
    }

    readonly property var _overlayRegistry: ({
        "launcher": {
            item: launcher,
            defaultTab: "apps",
            guardKey: "",
            openFn: function(tab) { launcher.open(tab || "apps"); },
            closeFn: function() { launcher.close(); }
        },
        "control-center": {
            item: controlCenter,
            defaultTab: "main",
            guardKey: "",
            openFn: function(tab) { controlCenter.open(tab || "main"); },
            closeFn: function() { controlCenter.close(); }
        },
        "calendar": {
            registryKey: "control-center",
            alias: true,
            item: controlCenter,
            defaultTab: "calendar",
            guardKey: "",
            isOpenFn: function() { return controlCenter.active && controlCenter.activeTab === "calendar"; },
            openFn: function(_tab) { controlCenter.open("calendar"); },
            closeFn: function() { controlCenter.close(); }
        },
        "notifications": {
            item: notificationShade,
            defaultTab: "",
            guardKey: "panel:notifications",
            openFn: function(_tab) { notificationShade.open(); },
            closeFn: function() { notificationShade.close(); }
        },
        "quick-settings": {
            item: quickSettingsShade,
            defaultTab: "",
            guardKey: "panel:quick-settings",
            openFn: function(_tab) { quickSettingsShade.open(); },
            closeFn: function() { quickSettingsShade.close(); }
        },
        "clipboard": {
            item: clipboardPanel,
            defaultTab: "",
            guardKey: "",
            openFn: function(_tab) { clipboardPanel.open(); },
            closeFn: function() { clipboardPanel.close(); }
        },
        "recents": {
            item: recentsOverview,
            defaultTab: "",
            guardKey: "recents:toggle",
            openFn: function(_tab) { recentsOverview.open(); },
            closeFn: function() { recentsOverview.close(); }
        },
        "switcher": {
            item: windowSwitcher,
            defaultTab: "",
            guardKey: "",
            openFn: function(_tab) { windowSwitcher.handleAction("hold"); },
            closeFn: function() { windowSwitcher.close(); }
        },
        "session": {
            item: sessionMenu,
            defaultTab: "",
            guardKey: "",
            openFn: function(_tab) { sessionMenu.open(); },
            closeFn: function() { sessionMenu.close(); }
        },
        "attos-jobs": {
            item: attosJobsPanel,
            defaultTab: "",
            guardKey: "",
            openFn: function(_tab) { attosJobsPanel.open(); },
            closeFn: function() { attosJobsPanel.close(); }
        },
        "tailscale": {
            item: tailscalePopup,
            defaultTab: "",
            guardKey: "",
            openFn: function(_tab) { tailscalePopup.open(); },
            closeFn: function() { tailscalePopup.close(); }
        },
        "quick-note": {
            item: quickNotePanel,
            defaultTab: "",
            guardKey: "",
            openFn: function(_tab) { quickNotePanel.open(); },
            closeFn: function() { quickNotePanel.close(); }
        },
        "multitask": {
            item: multitaskMenu,
            defaultTab: "",
            guardKey: "",
            openFn: function(_tab) { multitaskMenu.open(); },
            closeFn: function() { multitaskMenu.close(); }
        },
        "help": {
            item: cheatSheetOverlay,
            defaultTab: "",
            guardKey: "",
            openFn: function(_tab) { cheatSheetOverlay.open(); },
            closeFn: function() { cheatSheetOverlay.close(); }
        },
        "cheatsheet": {
            item: cheatSheetOverlay,
            alias: true,
            registryKey: "help",
            defaultTab: "",
            guardKey: "",
            openFn: function(_tab) { cheatSheetOverlay.open(); },
            closeFn: function() { cheatSheetOverlay.close(); }
        }
    })

    function _overlayEntry(name) {
        if (!name || !Object.prototype.hasOwnProperty.call(root._overlayRegistry, name)) {
            return null;
        }
        return root._overlayRegistry[name];
    }

    function hasAnyOverlayOpen() {
        const keys = Object.keys(root._overlayRegistry);
        for (let i = 0; i < keys.length; i++) {
            const entry = root._overlayRegistry[keys[i]];
            if (entry && !entry.alias && entry.item && entry.item.active) {
                return true;
            }
        }
        return false;
    }

    function closeAllOverlays(exceptName) {
        const exceptEntry = root._overlayEntry(exceptName);
        const exceptItem = exceptEntry ? exceptEntry.item : null;
        const keys = Object.keys(root._overlayRegistry);
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            const entry = root._overlayRegistry[k];
            if (!entry || entry.alias || !entry.item) continue;
            if (k === exceptName || (exceptItem && entry.item === exceptItem)) continue;
            entry.closeFn();
        }
    }

    Process {
        id: settingsAppProc
        property string fallbackAction: ""
        property string fallbackPage: ""
        onExited: function(code) {
            if (code !== 0 && fallbackAction.length > 0) {
                const act = fallbackAction;
                const pg = fallbackPage;
                fallbackAction = "";
                fallbackPage = "";
                if (act === "open") settingsWindow.open(pg);
                else if (act === "close") settingsWindow.close();
                else if (act === "toggle") settingsWindow.toggle(pg);
            }
        }
    }

    function _dispatchSettingsAction(action, page) {
        const act = String(action || "open").trim().toLowerCase();
        const pg = String(page || "").trim();
        const useExternal = String(Quickshell.env("PALE_FLINT_SETTINGS_EXTERNAL") || "").trim() === "1";
        if (!useExternal) {
            if (act === "open") settingsWindow.open(pg);
            else if (act === "close") settingsWindow.close();
            else if (act === "toggle") settingsWindow.toggle(pg);
            return;
        }
        settingsAppProc.fallbackAction = act;
        settingsAppProc.fallbackPage = pg;
        const cmd = pg.length > 0
            ? ["pale-flint-ctl", "settings", act, pg]
            : ["pale-flint-ctl", "settings", act];
        settingsAppProc.command = cmd;
        settingsAppProc.running = true;
    }

    function openOverlay(name, tab, skipGameModeGuard) {
        if (name === "settings") {
            root.dispatchDockAction("hide");
            root.closeAllOverlays("");
            root._dispatchSettingsAction("open", tab || "");
            return true;
        }
        const entry = root._overlayEntry(name);
        if (!entry) return false;
        if (!skipGameModeGuard && entry.guardKey && !gameModeSvc.checkEdgeGesture(entry.guardKey)) return false;
        root.dispatchDockAction("hide");
        root.closeAllOverlays(entry.registryKey || name);
        entry.openFn(tab || entry.defaultTab || "");
        return true;
    }

    function closeOverlay(name) {
        if (!name || name === "all") {
            root.closeAllOverlays("");
            return;
        }
        if (name === "settings") {
            root._dispatchSettingsAction("close", "");
            return;
        }
        const entry = root._overlayEntry(name);
        if (entry) entry.closeFn();
    }

    function performPanelToggle(name, skipGameModeGuard) {
        const skipGuard = !!skipGameModeGuard;
        if (name === "droidloom") {
            droidloomSvc.toggle();
            return;
        }
        if (name === "settings") {
            if (!settingsWindow.active) {
                root.dispatchDockAction("hide");
                root.closeAllOverlays("");
            }
            root._dispatchSettingsAction("toggle", "");
            return;
        }
        const entry = root._overlayEntry(name);
        if (!entry) return;
        const wasOpen = entry.isOpenFn ? entry.isOpenFn() : !!(entry.item && entry.item.active);
        if (!wasOpen && !skipGuard && entry.guardKey && !gameModeSvc.checkEdgeGesture(entry.guardKey)) return;
        if (!wasOpen) {
            root.dispatchDockAction("hide");
        }
        root.closeAllOverlays(entry.registryKey || name);
        if (wasOpen) entry.closeFn();
        else entry.openFn(entry.defaultTab || "");
    }

    function performHomeShow() {
        root.dispatchDockAction("hide");
        root.closeAllOverlays("");
        const homeWs = (Config.tablet && typeof Config.tablet.homeWorkspaceId === "number")
            ? Config.tablet.homeWorkspaceId
            : 1;
        const plan = HomeWorkspaceModel.planHomeReturn(homeWs, CompositorAdapter.toplevels);
        for (let i = 0; i < plan.moveCommands.length; i++) {
            const cmd = plan.moveCommands[i];
            CompositorAdapter.moveToplevelToWorkspace(cmd.address, cmd.workspaceId, true);
        }
        CompositorAdapter.focusHomeWorkspace(plan.focusWorkspace);
        root.dispatchBarAction("hide");
    }

    function performSlideOverAction(action, arg) {
        if (action === "toggle") {
            slideOverSvc.toggle();
        } else if (action === "show") {
            slideOverSvc.show();
        } else if (action === "hide") {
            slideOverSvc.hide();
        } else if (action === "attach") {
            slideOverSvc.attach(arg || "");
            snapPreviewOverlay.showZone("slideover-" + slideOverSvc.edge);
        } else if (action === "detach") {
            slideOverSvc.detach(arg || "");
        } else if (action === "next") {
            slideOverSvc.cycle(1);
        } else if (action === "prev") {
            slideOverSvc.cycle(-1);
        } else if (action === "edge") {
            if (!arg || arg === "toggle") slideOverSvc.toggleEdge();
            else slideOverSvc.setEdge(arg);
            snapPreviewOverlay.showZone("slideover-" + slideOverSvc.edge);
        } else if (action === "edge-swipe") {
            slideOverSvc.edgeSwipe(arg || "");
        }
    }

    // ==================== OPT-IN TEST DEBUG IPC ====================
    function _debugMonitors() {
        const raw = CompositorAdapter.monitors || [];
        const out = [];
        for (let i = 0; i < raw.length; i++) {
            const m = raw[i];
            if (!m) continue;
            const rect = CompositorAdapter.logicalMonitorRect(m);
            out.push({
                name: rect.name || String(m.name || ""),
                x: rect.x,
                y: rect.y,
                width: rect.width,
                height: rect.height,
                scale: Number(m.scale || 1),
                transform: rect.transform
            });
        }
        return out;
    }

    function _debugOpenPanels() {
        const open = [];
        const keys = Object.keys(root._overlayRegistry);
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            const entry = root._overlayRegistry[k];
            if (!entry || entry.alias || !entry.item) continue;
            if (entry.item.active) open.push(k);
        }
        if (settingsWindow.active) open.push("settings");
        return open;
    }

    function _buildDebugState() {
        const mons = root._debugMonitors();
        const ws = CompositorAdapter.activeWorkspace;
        const tops = CompositorAdapter.toplevels || [];
        const topSummary = [];
        for (let i = 0; i < tops.length; i++) {
            const t = tops[i];
            if (!t) continue;
            topSummary.push({
                address: String(t.address || ""),
                appId: String(t.appId || t.wmClass || ""),
                title: String(t.title || "").slice(0, 60),
                workspaceId: typeof t.workspaceId === "number" ? t.workspaceId : -1
            });
        }
        return {
            compositor: String(CompositorAdapter.backend || "mock"),
            hyprlandReady: !!CompositorAdapter.hyprlandReady,
            monitors: mons,
            monitorCount: mons.length,
            activeWorkspace: ws ? {
                id: typeof ws.id === "number" ? ws.id : -1,
                name: String(ws.name || "")
            } : null,
            profile: String(Profile.activeProfile || ""),
            configuredProfile: String(Profile.configuredProfile || ""),
            isTablet: !!Profile.isTablet,
            isPortrait: !!Profile.isPortrait,
            theme: String(Theme.mode || ""),
            themePreset: String(Theme.preset || ""),
            tabletWindowMode: String(Profile.tabletDisplayMode || ""),
            gameModeActive: !!gameModeSvc.active,
            suppressTouchGestures: !!gameModeSvc.suppressTouchGestures,
            locked: !!lockScreen.locked,
            homeVisible: !!root.isHomeVisible,
            openPanels: root._debugOpenPanels(),
            toplevelCount: topSummary.length,
            toplevels: topSummary
        };
    }

    function _buildDebugLayout() {
        const surfaceList = [];
        const itemList = [];
        const idCounter = { next: 1 };

        const sbList = statusBarVariants.instances || [];
        for (let i = 0; i < sbList.length; i++) {
            DebugLayoutModel.collectSurface("StatusBar", sbList[i], false, surfaceList, itemList, idCounter);
        }
        const dockList = dockVariants.instances || [];
        for (let i = 0; i < dockList.length; i++) {
            DebugLayoutModel.collectSurface("Dock", dockList[i], false, surfaceList, itemList, idCounter);
        }
        if (homeScreenLoader.item) {
            DebugLayoutModel.collectSurface("HomeScreen", homeScreenLoader.item, root.isHomeVisible, surfaceList, itemList, idCounter);
        }
        DebugLayoutModel.collectSurface("Launcher", launcher, launcher.active, surfaceList, itemList, idCounter);
        if (controlCenterLoader.item) {
            DebugLayoutModel.collectSurface("ControlCenter", controlCenterLoader.item, controlCenter.active, surfaceList, itemList, idCounter);
        }
        if (quickSettingsShadeLoader.item) {
            DebugLayoutModel.collectSurface("QuickSettingsShade", quickSettingsShadeLoader.item, quickSettingsShade.active, surfaceList, itemList, idCounter);
        }
        if (notificationShadeLoader.item) {
            DebugLayoutModel.collectSurface("NotificationShade", notificationShadeLoader.item, notificationShade.active, surfaceList, itemList, idCounter);
        }
        if (recentsOverviewLoader.item) {
            DebugLayoutModel.collectSurface("RecentsOverview", recentsOverviewLoader.item, recentsOverview.active, surfaceList, itemList, idCounter);
        }
        DebugLayoutModel.collectSurface("SessionMenu", sessionMenu, sessionMenu.active, surfaceList, itemList, idCounter);
        if (clipboardPanelLoader.item) {
            DebugLayoutModel.collectSurface("ClipboardPanel", clipboardPanelLoader.item, clipboardPanel.active, surfaceList, itemList, idCounter);
        }
        if (quickNotePanelLoader.item) {
            DebugLayoutModel.collectSurface("QuickNotePanel", quickNotePanelLoader.item, quickNotePanel.active, surfaceList, itemList, idCounter);
        }
        if (windowSwitcherLoader.item) {
            DebugLayoutModel.collectSurface("WindowSwitcher", windowSwitcherLoader.item, windowSwitcher.active, surfaceList, itemList, idCounter);
        }
        if (attosJobsPanelLoader.item) {
            DebugLayoutModel.collectSurface("AttosJobsPanel", attosJobsPanelLoader.item, attosJobsPanel.active, surfaceList, itemList, idCounter);
        }
        if (tailscalePopupLoader.item) {
            DebugLayoutModel.collectSurface("TailscalePopup", tailscalePopupLoader.item, tailscalePopup.active, surfaceList, itemList, idCounter);
        }
        if (cheatSheetOverlayLoader.item) {
            DebugLayoutModel.collectSurface("CheatSheetOverlay", cheatSheetOverlayLoader.item, cheatSheetOverlay.active, surfaceList, itemList, idCounter);
        }
        DebugLayoutModel.collectSurface("MultitaskMenu", multitaskMenu, multitaskMenu.active, surfaceList, itemList, idCounter);
        DebugLayoutModel.collectSurface("SettingsWindow", settingsWindow, settingsWindow.active, surfaceList, itemList, idCounter);

        return {
            profile: String(Profile.activeProfile || ""),
            theme: String(Theme.mode || ""),
            monitors: root._debugMonitors(),
            surfaces: surfaceList,
            items: itemList
        };
    }

    // ==================== IPC ROUTER ====================
    IpcRouter {
        id: ipcRouter
        debugStateProvider: ipcRouter.testIpcEnabled ? function() { return root._buildDebugState(); } : null
        debugLayoutProvider: ipcRouter.testIpcEnabled ? function() { return root._buildDebugLayout(); } : null

        onPanelToggleRequested: function(name) {
            root.performPanelToggle(name, ipcRouter.skipGameModeGuard);
        }

        onPanelOpenRequested: function(name, tab) {
            root.openOverlay(name, tab, ipcRouter.skipGameModeGuard);
        }

        onPanelCloseRequested: function(name) {
            root.closeOverlay(name);
        }

        onConfigReloadRequested: {
            Config.reload();
        }

        onSettingsActionRequested: function(action, page) {
            root._dispatchSettingsAction(action, page || "");
        }

        onLauncherOpenRequested: function(mode) {
            root.openOverlay("launcher", mode || "apps", ipcRouter.skipGameModeGuard);
        }

        onDockActionRequested: function(action) {
            if (!ipcRouter.skipGameModeGuard && action === "peek" && !gameModeSvc.checkEdgeGesture("dock:peek")) return;
            root.dispatchDockAction(action);
        }

        onBarActionRequested: function(action) {
            if (!ipcRouter.skipGameModeGuard && action === "peek" && !gameModeSvc.checkEdgeGesture("bar:peek")) return;
            root.dispatchBarAction(action);
        }

        onHomeShowRequested: {
            if (!ipcRouter.skipGameModeGuard && !gameModeSvc.checkEdgeGesture("home:show")) return;
            root.performHomeShow();
        }

        onNavActionRequested: function(action) {
            if (action === "back") {
                if (root.hasAnyOverlayOpen()) {
                    root.closeAllOverlays("");
                } else {
                    CompositorAdapter.sendBack();
                }
            }
        }

        onSessionActionRequested: function(action) {
            if (action === "lock") {
                root.closeAllOverlays("");
                lockScreen.lock();
            } else if (action === "logout") {
                root.closeAllOverlays("");
                sessionLogoutProc.command = [
                    "sh", "-c",
                    "if command -v uwsm >/dev/null 2>&1 && uwsm check is-active >/dev/null 2>&1; then " +
                    "exec uwsm stop; " +
                    "elif [ -n \"${HYPRLAND_INSTANCE_SIGNATURE:-}\" ] && command -v hyprctl >/dev/null 2>&1; then " +
                    "hyprctl eval 'hl.dsp.exit()' >/dev/null 2>&1 || hyprctl dispatch exit >/dev/null 2>&1 || true; " +
                    "elif [ -n \"${XDG_SESSION_ID:-}\" ] && command -v loginctl >/dev/null 2>&1; then " +
                    "exec loginctl terminate-session \"$XDG_SESSION_ID\"; " +
                    "fi"
                ];
                sessionLogoutProc.running = true;
            } else if (action === "menu") {
                if (lockScreen.locked) {
                    lockScreen.togglePowerMenu();
                } else {
                    root.performPanelToggle("session", true);
                }
            }
        }

        onMonitorsActionRequested: function(action) {
            if (action === "on") {
                root.dpmsOff = false;
                CompositorAdapter.setMonitorPower("", true);
            } else if (action === "off") {
                root.dpmsOff = true;
                CompositorAdapter.setMonitorPower("", false);
            } else if (action === "toggle") {
                root.dpmsOff = !root.dpmsOff;
                CompositorAdapter.toggleMonitorsPower();
            }
        }

        onAudioActionRequested: function(action) {
            audioSvc.handleAction(action);
        }

        onBrightnessActionRequested: function(action) {
            brightnessSvc.handleAction(action);
        }

        onMediaActionRequested: function(action) {
            mprisSvc.handleAction(action);
        }

        onRecorderActionRequested: function(action) {
            if (action === "toggle") recorderSvc.toggle();
            else if (action === "start") recorderSvc.start();
            else if (action === "stop") recorderSvc.stop();
        }

        onScreenshotActionRequested: function(mode) {
            if (mode === "preview-dismiss") {
                screenshotPreviewToast.dismiss();
            } else {
                screenshotSvc.capture(mode);
            }
        }

        onSwitcherActionRequested: function(action) {
            if (action === "mru-next" || action === "mru-prev") {
                const curAddr = CompositorAdapter.activeToplevel ? String(CompositorAdapter.activeToplevel.address || "") : "";
                const target = QuickSwitch.stepMru(
                    root.mruOrder,
                    CompositorAdapter.toplevels,
                    curAddr,
                    action === "mru-prev" ? "prev" : "next",
                    tabletWindowSvc.stashedAddressMap()
                );
                if (target) {
                    CompositorAdapter.focusToplevel(target);
                }
                return;
            }
            root.closeAllOverlays("switcher");
            windowSwitcher.handleAction(action);
        }

        onOskActionRequested: function(action) {
            oskAutoSvc.requestOskCommand(action);
        }

        onWindowActionRequested: function(action) {
            if (action === "float") tabletWindowSvc.toggleFreeform("");
            else if (action === "maximize") tabletWindowSvc.maximize("");
            else if (action === "split") {
                tabletWindowSvc.enterSplit("", "");
                snapPreviewOverlay.showZone("left", tabletWindowSvc.splitRatio);
            } else if (action === "split-swap") {
                tabletWindowSvc.swapSplit();
                snapPreviewOverlay.showZone("right", tabletWindowSvc.splitRatio);
            } else if (action === "stash") tabletWindowSvc.stashWindow("");
            else if (action === "unstash") tabletWindowSvc.unstashWindow("");
        }

        onWindowSplitRatioRequested: function(ratioSpec) {
            const spec = String(ratioSpec || "cycle").trim().toLowerCase();
            if (!spec || spec === "cycle") {
                tabletWindowSvc.cycleSplitRatio();
            } else {
                tabletWindowSvc.setSplitRatio(Number(spec));
            }
            snapPreviewOverlay.showZone("left", tabletWindowSvc.splitRatio);
        }

        onWindowSnapCornerRequested: function(cornerSpec) {
            const targetCorner = cornerSpec || "next";
            tabletWindowSvc.snapCorner("", targetCorner);
            snapPreviewOverlay.showZone(targetCorner === "next" ? "top-right" : targetCorner);
        }

        onWindowPreviewRequested: function(zone) {
            snapPreviewOverlay.showZone(zone || "maximize", tabletWindowSvc.splitRatio);
        }

        onTabletGameModeRequested: function(mode) {
            gameModeSvc.setManual(mode);
        }

        onWorkspaceActionRequested: function(action, workspaceId) {
            if (action === "focus") CompositorAdapter.focusWorkspace(workspaceId);
            else if (action === "next") CompositorAdapter.stepWorkspace(1);
            else if (action === "prev") CompositorAdapter.stepWorkspace(-1);
        }

        onGestureActionRequested: function(action, arg) {
            if (action === "swipe-h") {
                if (!gameModeSvc.checkFullscreenGesture("gesture:swipe-h")) return;
                const dir = (String(arg || "").trim().toLowerCase() === "prev") ? "prev" : "next";
                if (Profile.isTabletFullscreen) {
                    ipcRouter.switcherAction(dir === "prev" ? "mru-prev" : "mru-next");
                } else {
                    CompositorAdapter.stepWorkspace(dir === "prev" ? -1 : 1);
                }
            } else if (action === "home-3f") {
                if (!gameModeSvc.checkFullscreenGesture("gesture:home-3f")) return;
                root.performHomeShow();
            }
        }

        onSlideOverActionRequested: function(action, arg) {
            if (action === "edge-swipe") {
                const e = String(arg || "").trim().toLowerCase();
                if ((e === "left" || e === "right") && e !== slideOverSvc.edge) return;
                if (slideOverSvc.stackCount === 0) return;
                if (!ipcRouter.skipGameModeGuard && !slideOverSvc.visible && !gameModeSvc.checkEdgeGesture("slideover:show")) return;
                root.performSlideOverAction("edge-swipe", e);
                return;
            }
            if (!ipcRouter.skipGameModeGuard && (action === "toggle" || action === "show") && !slideOverSvc.visible && slideOverSvc.stackCount > 0 && !gameModeSvc.checkEdgeGesture("slideover:show")) return;
            root.performSlideOverAction(action, arg);
        }

        onNoteActionRequested: function(action, text) {
            if (action === "toggle") {
                root.performPanelToggle("quick-note", ipcRouter.skipGameModeGuard);
            } else if (action === "open") {
                root.openOverlay("quick-note", "", ipcRouter.skipGameModeGuard);
            } else if (action === "close") {
                root.closeOverlay("quick-note");
            } else if (action === "append") {
                quickNoteSvc.appendText(text || "");
            }
        }

        onDisplayHzRequested: function(rateSpec) {
            const spec = String(rateSpec || "cycle").trim().toLowerCase();
            if (!spec || spec === "cycle") {
                displayModeSvc.cycleRefreshRate();
            } else {
                const hz = Number(spec);
                if (!isNaN(hz) && hz > 0) displayModeSvc.setRefreshRate(hz);
            }
        }

        onDisplayExtraDimRequested: function(action, arg) {
            extraDimSvc.handleIpc(action, arg);
        }

        onPowerChargeLimitRequested: function(action, arg) {
            if (action === "on") chargeLimitSvc.setEnabled(true);
            else if (action === "off") chargeLimitSvc.setEnabled(false);
            else if (action === "toggle") chargeLimitSvc.toggle();
            else if (action === "set") {
                const pct = Number(arg);
                if (!isNaN(pct)) chargeLimitSvc.setLimit(pct);
            }
        }

        onLockPeekRequested: function(seconds) {
            const notifCfg = Config.notifications || ({});
            const fallbackSec = (typeof notifCfg.peekDurationSec === "number")
                ? notifCfg.peekDurationSec
                : 6;
            const sec = seconds > 0 ? seconds : fallbackSec;
            if (lockScreen.locked) {
                lockScreen.prepareForNotificationPeek();
                idleSvc.startNotificationPeek(sec);
            }
        }

        onUserWakeRequested: {
            if (idleSvc.notificationPeekActive) {
                idleSvc.cancelNotificationPeek(true);
            } else {
                idleSvc.markUserWake();
            }
        }
    }

    // ==================== CORE SURFACES ====================
    WallpaperLayer {
        id: wallpaperLayer
    }

    readonly property bool anyShadeOpen: !!(notificationShade.active
        || quickSettingsShade.active
        || controlCenter.active)
    readonly property bool anyOverlayExceptMultitask: !!(
        launcher.active
        || controlCenter.active
        || notificationShade.active
        || quickSettingsShade.active
        || clipboardPanel.active
        || recentsOverview.active
        || windowSwitcher.active
        || sessionMenu.active
        || attosJobsPanel.active
        || tailscalePopup.active
        || quickNotePanel.active
    )
    readonly property bool anyOverlayActive: anyOverlayExceptMultitask || multitaskMenu.active
    property bool anyStatusBarPeekActive: false
    property bool anyDockPeeking: false

    readonly property int effectiveTopBarInset: {
        const list = statusBarVariants.instances;
        const mon = CompositorAdapter.focusedMonitor;
        const monName = (mon && mon.name) ? String(mon.name) : "";
        if (list && list.length > 0) {
            for (let i = 0; i < list.length; i++) {
                const inst = list[i];
                if (inst && (monName.length === 0 || (inst.screen && String(inst.screen.name || "") === monName))) {
                    if (inst.barState && typeof inst.barState.exclusiveZone === "number") {
                        return inst.barState.exclusiveZone;
                    }
                }
            }
        }
        if (!Profile.isTabletFullscreen) return Profile.barHeight;
        const alwaysVis = !!(Config.bar && Config.bar.tabletAlwaysVisible === true);
        const reserve = !Config.bar || Config.bar.tabletReserveSpace !== false;
        return (alwaysVis && reserve) ? Profile.barHeight : 0;
    }

    function _syncStatusBarPeekState() {
        const list = statusBarVariants.instances;
        let any = false;
        if (list) {
            for (let i = 0; i < list.length; i++) {
                if (list[i] && list[i].tabletPeekActive) {
                    any = true;
                    break;
                }
            }
        }
        root.anyStatusBarPeekActive = any;
    }

    function _syncDockPeekState() {
        const list = dockVariants.instances;
        let any = false;
        if (list) {
            for (let i = 0; i < list.length; i++) {
                if (list[i] && list[i].overlayPeeking) {
                    any = true;
                    break;
                }
            }
        }
        root.anyDockPeeking = any;
    }

    function dispatchBarAction(action) {
        const list = statusBarVariants.instances;
        if (!list) return;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].handleAction) {
                list[i].handleAction(action);
            }
        }
        root._syncStatusBarPeekState();
    }

    function dispatchDockAction(action) {
        const list = dockVariants.instances;
        if (!list) return;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].handleAction) {
                list[i].handleAction(action);
            }
        }
        root._syncDockPeekState();
    }

    function dispatchBinding(bindingStr, skipGameModeGuard) {
        const act = GestureBindings.resolveAction(bindingStr);
        if (!act || act.kind === "none") return;
        if (act.kind === "exec") {
            CompositorAdapter.execApp(act.command);
            return;
        }
        const args = act.args || [];
        const action = args.length > 0 ? args[0] : "";
        const rest = args.length > 1 ? args.slice(1) : [];
        ipcRouter.dispatch(act.target, action, rest, { skipGameModeGuard: !!skipGameModeGuard });
    }

    Variants {
        id: statusBarVariants
        model: Quickshell.screens

        StatusBar {
            required property ShellScreen modelData
            screen: modelData
            audioService: audioSvc
            brightnessService: brightnessSvc
            mprisService: mprisSvc
            powerService: powerSvc
            networkService: networkSvc
            bluetoothService: bluetoothSvc
            notificationService: notificationSvc
            customBarModuleService: customBarModuleSvc
            sysmonService: sysmonSvc
            clockCalendarService: clockCalSvc
            attosJobsCount: attosJobsSvc.count
            attosJobsPreparingForShutdown: attosJobsSvc.preparingForShutdown
            recordingActive: recorderSvc.recording
            recordingElapsedText: recorderSvc.elapsedText
            tailscaleConnected: tailscaleSvc.connected
            isHomeVisible: root.isHomeVisible
            anyShadeOpen: root.anyShadeOpen
            gameModeActive: gameModeSvc.active
            gameModeSuppressTouch: gameModeSvc.suppressTouchGestures
            gameModeService: gameModeSvc
            trueFullscreenActive: root.activeWindowTrueFullscreen
            hasActiveToplevel: !!(CompositorAdapter.activeToplevel && String(CompositorAdapter.activeToplevel.address || "").length > 0)
            multitaskActive: multitaskMenu.active
            controlCenterOpen: controlCenter.active
            isSplitActive: tabletWindowSvc.isSplitActive
            isSlideOverActive: slideOverSvc.visible
            dpmsOff: root.dpmsOff
            onTabletPeekActiveChanged: root._syncStatusBarPeekState()

            onLauncherRequested: ipcRouter.launcherOpen("apps")
            onCalendarRequested: ipcRouter.panelOpen("control-center", "calendar")
            onNotificationsRequested: ipcRouter.panelToggle("notifications")
            onQuickSettingsRequested: ipcRouter.panelToggle("quick-settings")
            onNotificationsPullRequested: root.openOverlay("notifications", "", true)
            onQuickSettingsPullRequested: root.openOverlay("quick-settings", "", true)
            onControlCenterRequested: ipcRouter.panelToggle("control-center")
            onSystemTabRequested: ipcRouter.panelOpen("control-center", "system")
            onClipboardRequested: ipcRouter.panelToggle("clipboard")
            onSessionMenuRequested: root.performPanelToggle("session", true)
            onAttosJobsRequested: ipcRouter.panelToggle("attos-jobs")
            onTailscaleRequested: ipcRouter.panelToggle("tailscale")
            onRecorderToggleRequested: recorderSvc.toggle()
            onHomeRequested: root.performHomeShow()
            onMultitaskRequested: root.performPanelToggle("multitask", true)
            onOskToggleRequested: ipcRouter.dispatch("osk", "toggle", [])
            onHotCornerTriggered: function(action) {
                root.dispatchBinding(action);
            }
        }
    }

    Variants {
        id: statusBarTriggerVariants
        model: Quickshell.screens

        StatusBarPeekTrigger {
            required property ShellScreen modelData
            screen: modelData
            isHomeVisible: root.isHomeVisible
            anyShadeOpen: root.anyShadeOpen
            tabletPeekActive: root.anyStatusBarPeekActive
            gameModeActive: gameModeSvc.active
            gameModeSuppressTouch: gameModeSvc.suppressTouchGestures
            trueFullscreenActive: root.activeWindowTrueFullscreen
            gameModeService: gameModeSvc
            onPeekRequested: root.dispatchBarAction("peek")
            onNotificationsPullRequested: root.openOverlay("notifications", "", true)
            onQuickSettingsPullRequested: root.openOverlay("quick-settings", "", true)
        }
    }

    Variants {
        id: dockVariants
        model: Quickshell.screens

        Dock {
            required property ShellScreen modelData
            targetScreen: modelData
            appRegistry: appRegistrySvc
            notificationService: notificationSvc
            tabletWindowService: tabletWindowSvc
            slideOverService: slideOverSvc
            isHomeVisible: root.isHomeVisible
            gameModeSuppressTouch: gameModeSvc.suppressTouchGestures
            dragRevealProgress: navBar.dockRevealProgress
            onOverlayPeekingChanged: root._syncDockPeekState()
            onLauncherRequested: ipcRouter.launcherOpen("apps")
            onDockDragZoneChanged: function(zone) {
                if (zone && zone !== "cancel") {
                    snapPreviewOverlay.showZone(zone, 0.5, true, true);
                } else {
                    snapPreviewOverlay.hide();
                }
            }
            onDockDragEnded: snapPreviewOverlay.hide()
        }
    }

    DockController {
        id: homeDockCtrl
        isHomeVisible: root.isHomeVisible
    }

    LazyLoader {
        id: homeScreenLoader
        active: Profile.homeScreenEnabled

        HomeScreen {
            id: homeScreen
            appRegistry: appRegistrySvc
            mprisService: mprisSvc
            powerService: powerSvc
            notificationService: notificationSvc
            dockController: homeDockCtrl
            droidloomService: droidloomSvc
            clockCalendarService: clockCalSvc
            calendarEvents: calDavSvc.events
            tailscaleConnected: tailscaleSvc.connected
            attosJobsRunning: attosJobsSvc.count
            isHomeVisible: root.isHomeVisible
            onCalendarRequested: ipcRouter.panelOpen("control-center", "calendar")
            onNotificationsRequested: ipcRouter.panelToggle("notifications")
            onAttosJobsRequested: ipcRouter.panelToggle("attos-jobs")
            onSpotlightRequested: ipcRouter.launcherOpen("apps")
        }
    }

    MultitaskMenu {
        id: multitaskMenu
        tabletWindowService: tabletWindowSvc
        slideOverService: slideOverSvc
        isHomeVisible: root.isHomeVisible
        gameModeActive: gameModeSvc.active
        anyShadeOpen: root.anyShadeOpen
        trueFullscreenActive: root.activeWindowTrueFullscreen
        statusBarPeeking: root.anyStatusBarPeekActive
        dockPeeking: root.anyDockPeeking
        anyOverlayOpen: root.anyOverlayExceptMultitask
    }

    SplitDivider {
        id: splitDivider
        tabletWindowService: tabletWindowSvc
        isHomeVisible: root.isHomeVisible
        onPreviewZoneRequested: function(zone, ratio) {
            snapPreviewOverlay.showZone(zone, ratio, true);
        }
        onPreviewHideRequested: snapPreviewOverlay.hide()
    }

    Scope {
        id: splitPartnerPicker
        readonly property bool pickerVisible: Profile.isTablet
            && !root.isHomeVisible
            && tabletWindowSvc.isAwaitingSplitPartner
            && tabletWindowSvc.isSplitActiveOnCurrentWorkspace

        LazyLoader {
            id: splitPartnerPickerLoader
            active: splitPartnerPicker.pickerVisible

            SplitPartnerPicker {
                tabletWindowService: tabletWindowSvc
                appRegistry: appRegistrySvc
                isHomeVisible: root.isHomeVisible
            }
        }
    }

    FreeformDragHandle {
        id: freeformDragHandle
        tabletWindowService: tabletWindowSvc
        slideOverService: slideOverSvc
        isHomeVisible: root.isHomeVisible
        gameModeActive: gameModeSvc.active
        anyOverlayOpen: root.anyOverlayExceptMultitask || splitPartnerPicker.pickerVisible
    }

    FreeformHeader {
        id: freeformHeader
        tabletWindowService: tabletWindowSvc
        isHomeVisible: root.isHomeVisible
        onOskToggleRequested: ipcRouter.dispatch("osk", "toggle", [])
    }

    FreeformStashTab {
        id: freeformStashTab
        tabletWindowService: tabletWindowSvc
        appRegistry: appRegistrySvc
        gameModeSuppressTouch: gameModeSvc.suppressTouchGestures
    }

    SlideOverBar {
        id: slideOverBar
        slideOverService: slideOverSvc
        tabletWindowService: tabletWindowSvc
        gameModeService: gameModeSvc
    }

    NavBar {
        id: navBar
        gameModeService: gameModeSvc
        onBackRequested: {
            if (root.hasAnyOverlayOpen()) {
                root.closeAllOverlays("");
            } else {
                CompositorAdapter.sendBack();
            }
        }
        onHomeRequested: root.performHomeShow()
        onRecentsRequested: root.performPanelToggle("recents", true)
        onDockPeekRequested: root.dispatchDockAction("toggle")
        onQuickSwitchNextRequested: ipcRouter.switcherAction("mru-next")
        onQuickSwitchPrevRequested: ipcRouter.switcherAction("mru-prev")
        onGestureBindingTriggered: function(bindingStr) {
            root.dispatchBinding(bindingStr, true);
        }
        onOskToggleRequested: ipcRouter.dispatch("osk", "toggle", [])
    }

    NotificationToasts {
        id: notificationToasts
        notificationService: notificationSvc
    }

    ScreenshotPreviewToast {
        id: screenshotPreviewToast
        screenshotService: screenshotSvc
    }

    OsdOverlay {
        id: osdOverlay
    }

    AppLaunchOverlay {
        id: appLaunchOverlay
    }

    // Per-monitor SnapPreviewOverlay (shows on focused monitor).
    Variants {
        id: snapPreviewVariants
        model: Quickshell.screens

        SnapPreviewOverlay {
            required property var modelData
            screen: modelData
            topBarInset: root.effectiveTopBarInset
            navBarInset: Profile.navBarHeight
        }
    }

    QtObject {
        id: snapPreviewOverlay

        function _targetOverlay() {
            const list = snapPreviewVariants.instances;
            if (!list || list.length === 0) return null;
            const mon = CompositorAdapter.focusedMonitor;
            const monName = (mon && mon.name) ? String(mon.name) : "";
            if (monName.length > 0) {
                for (let i = 0; i < list.length; i++) {
                    if (list[i] && list[i].screen && String(list[i].screen.name || "") === monName) {
                        return list[i];
                    }
                }
            }
            return list[0];
        }

        function showZone(zone, ratio, persistent, showGuides) {
            const ov = _targetOverlay();
            return ov ? ov.showZone(zone, ratio, persistent, showGuides) : false;
        }

        function hide() {
            const list = snapPreviewVariants.instances;
            if (!list) return;
            for (let i = 0; i < list.length; i++) {
                if (list[i]) list[i].hide();
            }
        }
    }

    // Per-monitor ExtraDimOverlay (dims all monitors evenly).
    Variants {
        id: extraDimVariants
        model: Quickshell.screens

        ExtraDimOverlay {
            required property var modelData
            screen: modelData
        }
    }

    QtObject {
        id: extraDimSvc

        readonly property bool dimEnabled: {
            if (Config.display && Config.display.extraDim !== undefined) {
                if (typeof Config.display.extraDim === "boolean") return Config.display.extraDim;
                if (typeof Config.display.extraDim === "object" && Config.display.extraDim !== null) {
                    return !!Config.display.extraDim.enable;
                }
            }
            return false;
        }

        readonly property real dimIntensity: {
            if (Config.display && typeof Config.display.extraDimIntensity === "number") {
                return DimModel.clampIntensity(Config.display.extraDimIntensity);
            }
            if (Config.display && Config.display.extraDim && typeof Config.display.extraDim === "object"
                    && typeof Config.display.extraDim.intensity === "number") {
                return DimModel.clampIntensity(Config.display.extraDim.intensity);
            }
            return DimModel.DEFAULT_INTENSITY;
        }

        function setEnabled(on) {
            Config.setStateValue("display.extraDim.enable", !!on);
        }

        function toggle() {
            setEnabled(!dimEnabled);
        }

        function setIntensity(val) {
            Config.setStateValue("display.extraDim.intensity", DimModel.clampIntensity(val));
        }

        function handleIpc(action, arg) {
            const act = String(action || "toggle").trim().toLowerCase();
            if (act === "on" || act === "enable" || act === "true") {
                setEnabled(true);
            } else if (act === "off" || act === "disable" || act === "false") {
                setEnabled(false);
            } else if (act === "set") {
                const parsed = Number(arg);
                if (!isNaN(parsed)) {
                    setIntensity(parsed);
                    setEnabled(true);
                }
            } else {
                toggle();
            }
        }
    }

    Scope {
        id: polkitDialog
        property bool _loaded: false
        readonly property bool active: !!(polkitDialogLoader.item && polkitDialogLoader.item.active)
        readonly property bool isOpen: active

        Connections {
            target: polkitSvc
            function onIsActiveChanged() {
                if (polkitSvc.isActive) polkitDialog._loaded = true;
            }
        }

        LazyLoader {
            id: polkitDialogLoader
            active: polkitDialog._loaded || polkitSvc.isActive

            PolkitDialog {
                polkitService: polkitSvc
                oskAutoService: oskAutoSvc
            }
        }
    }

    SessionMenu {
        id: sessionMenu
        onSessionLockRequested: ipcRouter.sessionLock()
        onSessionLogoutRequested: ipcRouter.sessionLogout()
    }

    // ==================== WAVE 3 PANELS & SWITCHERS ====================
    Launcher {
        id: launcher
        appRegistry: appRegistrySvc
        systemdService: systemdSvc
        clipboardService: clipboardSvc
        tabletWindowService: tabletWindowSvc
        oskAutoService: oskAutoSvc
    }

    Scope {
        id: controlCenter
        property bool _loaded: false
        readonly property bool active: !!(controlCenterLoader.item && controlCenterLoader.item.active)
        readonly property bool isOpen: active
        readonly property string activeTab: controlCenterLoader.item ? controlCenterLoader.item.activeTab : "main"

        function open(tab) {
            _loaded = true;
            if (controlCenterLoader.item) controlCenterLoader.item.open(tab);
        }
        function close() {
            if (controlCenterLoader.item) controlCenterLoader.item.close();
        }
        function toggle(tab) {
            if (active) close();
            else open(tab);
        }

        LazyLoader {
            id: controlCenterLoader
            active: controlCenter._loaded

            ControlCenter {
                audioService: audioSvc
                brightnessService: brightnessSvc
                powerService: powerSvc
                networkService: networkSvc
                bluetoothService: bluetoothSvc
                notificationService: notificationSvc
                sysmonService: sysmonSvc
                attosJobsService: attosJobsSvc
                idleService: idleSvc
                mprisService: mprisSvc
                tailscaleService: tailscaleSvc
                sensorService: sensorSvc
                convergenceService: convergenceSvc
                droidloomService: droidloomSvc
                gameModeService: gameModeSvc
                displayModeService: displayModeSvc
                chargeLimitService: chargeLimitSvc
                extraDimOverlay: extraDimSvc
                customTileService: customTileSvc
                oskAutoService: oskAutoSvc
                caldavService: calDavSvc
                clockCalendarService: clockCalSvc
                calendarEvents: calDavSvc.events
                tailscaleConnected: tailscaleSvc.connected
                recordingActive: recorderSvc.recording
                dpmsOff: root.dpmsOff
                onSessionLockRequested: ipcRouter.sessionLock()
                onSessionMenuRequested: ipcRouter.panelOpen("session", "")
                onSettingsRequested: {
                    controlCenter.close();
                    root._dispatchSettingsAction("open", "");
                }
                onOpenSettingsPageRequested: function(pageId) {
                    controlCenter.close();
                    root._dispatchSettingsAction("open", pageId || "");
                }
                onSysmonRequested: {
                    controlCenter.close();
                    CompositorAdapter.execApp("pale-flint-ctl sysmon open");
                }
                onAttosJobsRequested: ipcRouter.panelToggle("attos-jobs")
                onClipboardRequested: ipcRouter.panelOpen("clipboard", "")
                onRecorderToggleRequested: ipcRouter.recorderActionRequested("toggle")
                onTailscaleRequested: ipcRouter.panelToggle("tailscale")
                onDroidloomRequested: ipcRouter.panelToggle("droidloom")
                onQuickNoteRequested: ipcRouter.panelToggle("quick-note")
            }
        }
    }

    Scope {
        id: clipboardPanel
        property bool _loaded: false
        readonly property bool active: !!(clipboardPanelLoader.item && clipboardPanelLoader.item.active)
        readonly property bool isOpen: active

        function open() {
            _loaded = true;
            if (clipboardPanelLoader.item) clipboardPanelLoader.item.open();
        }
        function close() {
            if (clipboardPanelLoader.item) clipboardPanelLoader.item.close();
        }
        function toggle() {
            if (active) close();
            else open();
        }

        LazyLoader {
            id: clipboardPanelLoader
            active: clipboardPanel._loaded

            ClipboardPanel {
                clipboardService: clipboardSvc
                oskAutoService: oskAutoSvc
            }
        }
    }

    Scope {
        id: quickNotePanel
        property bool _loaded: false
        readonly property bool active: !!(quickNotePanelLoader.item && quickNotePanelLoader.item.active)
        readonly property bool isOpen: active

        function open() {
            _loaded = true;
            if (quickNotePanelLoader.item) quickNotePanelLoader.item.open();
        }
        function close() {
            if (quickNotePanelLoader.item) quickNotePanelLoader.item.close();
        }
        function toggle() {
            if (active) close();
            else open();
        }

        LazyLoader {
            id: quickNotePanelLoader
            active: quickNotePanel._loaded

            QuickNotePanel {
                quickNoteService: quickNoteSvc
                oskAutoService: oskAutoSvc
            }
        }
    }

    Scope {
        id: notificationShade
        property bool _loaded: false
        readonly property bool active: !!(notificationShadeLoader.item && notificationShadeLoader.item.active)
        readonly property bool isOpen: active

        function open() {
            _loaded = true;
            if (notificationShadeLoader.item) notificationShadeLoader.item.open();
        }
        function close() {
            if (notificationShadeLoader.item) notificationShadeLoader.item.close();
        }
        function toggle() {
            if (active) close();
            else open();
        }

        LazyLoader {
            id: notificationShadeLoader
            active: notificationShade._loaded

            NotificationShade {
                notificationService: notificationSvc
                mprisService: mprisSvc
                droidloomService: droidloomSvc
                onSwitchToQuickSettings: root.openOverlay("quick-settings", "", true)
            }
        }
    }

    Scope {
        id: quickSettingsShade
        property bool _loaded: false
        readonly property bool active: !!(quickSettingsShadeLoader.item && quickSettingsShadeLoader.item.active)
        readonly property bool isOpen: active

        function open() {
            _loaded = true;
            if (quickSettingsShadeLoader.item) quickSettingsShadeLoader.item.open();
        }
        function close() {
            if (quickSettingsShadeLoader.item) quickSettingsShadeLoader.item.close();
        }
        function toggle() {
            if (active) close();
            else open();
        }

        LazyLoader {
            id: quickSettingsShadeLoader
            active: quickSettingsShade._loaded

            QuickSettingsShade {
                audioService: audioSvc
                brightnessService: brightnessSvc
                networkService: networkSvc
                bluetoothService: bluetoothSvc
                powerService: powerSvc
                notificationService: notificationSvc
                mprisService: mprisSvc
                idleService: idleSvc
                tailscaleService: tailscaleSvc
                customTileService: customTileSvc
                sensorService: sensorSvc
                convergenceService: convergenceSvc
                droidloomService: droidloomSvc
                gameModeService: gameModeSvc
                oskAutoService: oskAutoSvc
                displayModeService: displayModeSvc
                chargeLimitService: chargeLimitSvc
                extraDimOverlay: extraDimSvc
                tailscaleConnected: tailscaleSvc.connected
                recordingActive: recorderSvc.recording
                onSwitchToNotifications: root.openOverlay("notifications", "", true)
                onTailscaleRequested: ipcRouter.panelToggle("tailscale")
                onDroidloomRequested: ipcRouter.panelToggle("droidloom")
                onClipboardRequested: ipcRouter.panelOpen("clipboard", "")
                onQuickNoteRequested: ipcRouter.panelToggle("quick-note")
                onRecorderToggleRequested: ipcRouter.recorderActionRequested("toggle")
                onSettingsRequested: {
                    quickSettingsShade.close();
                    root._dispatchSettingsAction("open", "");
                }
                onOpenSettingsPageRequested: function(pageId) {
                    quickSettingsShade.close();
                    root._dispatchSettingsAction("open", pageId || "");
                }
                onSessionLockRequested: ipcRouter.sessionLock()
                onSessionMenuRequested: ipcRouter.panelOpen("session", "")
            }
        }
    }

    Scope {
        id: recentsOverview
        property bool _loaded: false
        readonly property bool active: !!(recentsOverviewLoader.item && recentsOverviewLoader.item.active)
        readonly property bool isOpen: active

        function open() {
            _loaded = true;
            if (recentsOverviewLoader.item) recentsOverviewLoader.item.open();
        }
        function close() {
            if (recentsOverviewLoader.item) recentsOverviewLoader.item.close();
        }
        function toggle() {
            if (active) close();
            else open();
        }

        LazyLoader {
            id: recentsOverviewLoader
            active: recentsOverview._loaded

            RecentsOverview {
                appRegistry: appRegistrySvc
                tabletWindowService: tabletWindowSvc
                slideOverService: slideOverSvc
                onHomeReturnRequested: root.performHomeShow()
            }
        }
    }

    Scope {
        id: windowSwitcher
        property bool _loaded: false
        readonly property bool active: !!(windowSwitcherLoader.item && windowSwitcherLoader.item.active)
        readonly property bool isOpen: active

        function handleAction(action) {
            _loaded = true;
            if (windowSwitcherLoader.item) windowSwitcherLoader.item.handleAction(action);
        }
        function open() {
            handleAction("hold");
        }
        function close() {
            if (windowSwitcherLoader.item) windowSwitcherLoader.item.close();
        }
        function toggle() {
            if (active) close();
            else open();
        }

        LazyLoader {
            id: windowSwitcherLoader
            active: windowSwitcher._loaded

            WindowSwitcher {
                appRegistry: appRegistrySvc
            }
        }
    }

    SettingsWindow {
        id: settingsWindow
        audioService: audioSvc
        brightnessService: brightnessSvc
        extraDimOverlay: extraDimSvc
        nightlightService: nightlightSvc
        wallpaperService: wallpaperSvc
        displayModeService: displayModeSvc
        networkService: networkSvc
        bluetoothService: bluetoothSvc
        tailscaleService: tailscaleSvc
        powerService: powerSvc
        chargeLimitService: chargeLimitSvc
        idleService: idleSvc
        sensorService: sensorSvc
        oskAutoService: oskAutoSvc
        gameModeService: gameModeSvc
        recorderService: recorderSvc
        screenshotService: screenshotSvc
        caldavService: calDavSvc
        customTileService: customTileSvc
        dockController: homeDockCtrl
        convergenceService: convergenceSvc
        notificationService: notificationSvc
        appRegistry: appRegistrySvc
        tabletWindowService: tabletWindowSvc
        slideOverService: slideOverSvc
        compositorAdapter: CompositorAdapter
    }

    // ==================== WAVE 5 SURFACES ====================
    Scope {
        id: attosJobsPanel
        property bool _loaded: false
        readonly property bool active: !!(attosJobsPanelLoader.item && attosJobsPanelLoader.item.active)
        readonly property bool isOpen: active

        function open() {
            _loaded = true;
            if (attosJobsPanelLoader.item) attosJobsPanelLoader.item.open();
        }
        function close() {
            if (attosJobsPanelLoader.item) attosJobsPanelLoader.item.close();
        }
        function toggle() {
            if (active) close();
            else open();
        }

        LazyLoader {
            id: attosJobsPanelLoader
            active: attosJobsPanel._loaded

            AttosJobsPanel {
                attosJobsService: attosJobsSvc
            }
        }
    }

    Scope {
        id: tailscalePopup
        property bool _loaded: false
        readonly property bool active: !!(tailscalePopupLoader.item && tailscalePopupLoader.item.active)
        readonly property bool isOpen: active

        function open() {
            _loaded = true;
            if (tailscalePopupLoader.item) tailscalePopupLoader.item.open();
        }
        function close() {
            if (tailscalePopupLoader.item) tailscalePopupLoader.item.close();
        }
        function toggle() {
            if (active) close();
            else open();
        }

        LazyLoader {
            id: tailscalePopupLoader
            active: tailscalePopup._loaded

            TailscalePopup {
                tailscaleService: tailscaleSvc
            }
        }
    }

    Scope {
        id: cheatSheetOverlay
        property bool _loaded: false
        readonly property bool active: !!(cheatSheetOverlayLoader.item && cheatSheetOverlayLoader.item.active)
        readonly property bool isOpen: active

        function open() {
            _loaded = true;
            if (cheatSheetOverlayLoader.item) cheatSheetOverlayLoader.item.open();
        }
        function close() {
            if (cheatSheetOverlayLoader.item) cheatSheetOverlayLoader.item.close();
        }
        function toggle() {
            if (active) close();
            else open();
        }

        LazyLoader {
            id: cheatSheetOverlayLoader
            active: cheatSheetOverlay._loaded

            CheatSheetOverlay {
            }
        }
    }

    SessionTouchKeyboard {
        id: sessionTouchKeyboard
        oskAutoService: oskAutoSvc
    }

    Scope {
        id: lockScreen

        property bool _isolatedLocked: false
        property bool _isolatedSpawning: false
        property bool _unlockRequested: false
        property var _rearmRetryTimestamps: []
        readonly property bool _useIsolated: (!Config.lockScreen || Config.lockScreen.isolatedProcess !== false)
            && CompositorAdapter.backend !== "mock"
            && Quickshell.env("QT_QPA_PLATFORM") !== "offscreen"
            && Quickshell.env("PALE_FLINT_COMPOSITOR") !== "mock"
        readonly property bool locked: _isolatedLocked || inProcessLockScreen.locked

        signal lockEngaged()
        signal lockReleased()
        signal userInteracted()

        function _snapshotPath() {
            const homeDir = Quickshell.env("HOME") || "";
            const xdgState = Quickshell.env("XDG_STATE_HOME") || (homeDir ? (homeDir + "/.local/state") : "");
            return xdgState ? (xdgState + "/pale-flint/lock-snapshot.json") : "";
        }

        function _writeLockSnapshot() {
            const path = _snapshotPath();
            if (!path) return;
            const hist = (notificationSvc && notificationSvc.history) ? notificationSvc.history : [];
            const payload = JSON.stringify({ history: hist, updatedAt: Date.now() });
            lockSnapshotWriteProc.command = [
                "sh", "-c",
                "dir=$(dirname -- \"$1\") && mkdir -p -- \"$dir\" && tmp=$(mktemp \"$dir/.lock-snapshot.XXXXXX\") && { printf '%s' \"$2\" > \"$tmp\" && chmod 600 \"$tmp\" && mv -f -- \"$tmp\" \"$1\" || { rm -f -- \"$tmp\"; exit 1; }; }",
                "sh", path, payload
            ];
            lockSnapshotWriteProc.running = true;
        }

        function _fallbackInProcess() {
            isolatedLockStopTimer.stop();
            _isolatedSpawning = false;
            _unlockRequested = false;
            _isolatedLocked = false;
            lockSpawnGuardTimer.stop();
            inProcessLockScreen.lock();
        }

        function _startIsolatedLock() {
            _isolatedSpawning = true;
            _isolatedLocked = true;
            lockSpawnGuardTimer.restart();
            isolatedLockProc.command = [
                "sh", "-c",
                "if [ -n \"${PALE_FLINT_LOCK_BIN:-}\" ]; then exec \"$PALE_FLINT_LOCK_BIN\"; " +
                "elif command -v systemctl >/dev/null 2>&1 && systemctl --user cat pale-flint-lock.service >/dev/null 2>&1; then " +
                "systemctl --user start pale-flint-lock.service || exit $?; " +
                "lock_pid=$(systemctl --user show -p MainPID --value pale-flint-lock.service 2>/dev/null || true); " +
                "if [ -n \"$lock_pid\" ] && [ \"$lock_pid\" -gt 1 ] 2>/dev/null && kill -0 \"$lock_pid\" 2>/dev/null; then " +
                "tail --pid=\"$lock_pid\" -f /dev/null 2>/dev/null || true; fi; " +
                "while systemctl --user is-active --quiet pale-flint-lock.service; do sleep 1; done; " +
                "if systemctl --user is-failed --quiet pale-flint-lock.service; then exit 1; fi; " +
                "elif command -v pale-flint-lock >/dev/null 2>&1; then exec pale-flint-lock; " +
                "else exit 127; fi"
            ];
            isolatedLockProc.running = false;
            isolatedLockProc.running = true;
        }

        function _finishIsolatedUnlock() {
            isolatedLockStopTimer.stop();
            lockSpawnGuardTimer.stop();
            _isolatedSpawning = false;
            _unlockRequested = false;
            _rearmRetryTimestamps = [];
            if (isolatedLockProc.running) {
                isolatedLockProc.running = false;
            }
            if (_isolatedLocked) {
                _isolatedLocked = false;
                lockScreen.lockReleased();
            }
        }

        function lock() {
            if (locked) return;
            if (!_useIsolated) {
                inProcessLockScreen.lock();
                return;
            }
            _writeLockSnapshot();
            _unlockRequested = false;
            _rearmRetryTimestamps = [];
            _startIsolatedLock();
            lockEngaged();
        }

        function unlock() {
            if (_isolatedLocked) {
                if (_unlockRequested) return;
                _unlockRequested = true;
                lockSpawnGuardTimer.stop();
                _isolatedSpawning = false;
                isolatedLockUnlockProc.command = [
                    "sh", "-c",
                    "id=$(qs list -a -j 2>/dev/null | jq -r '[.[] | select((.alive // true) != false and (.dead // false) != true) | select(((.config_path // .configPath // .path // \"\") | endswith(\"/lock.qml\"))) | .id] | last // empty'); " +
                    "[ -n \"$id\" ] && qs ipc -i \"$id\" call -- lock unlockNotify"
                ];
                isolatedLockUnlockProc.running = false;
                isolatedLockUnlockProc.running = true;
                isolatedLockStopTimer.restart();
            } else {
                inProcessLockScreen.unlock();
            }
        }

        function togglePowerMenu() {
            if (_isolatedLocked) {
                isolatedLockIpcProc.command = [
                    "sh", "-c",
                    "id=$(qs list -a -j 2>/dev/null | jq -r '[.[] | select((.alive // true) != false and (.dead // false) != true) | select(((.config_path // .configPath // .path // \"\") | endswith(\"/lock.qml\"))) | .id] | last // empty'); " +
                    "[ -n \"$id\" ] && qs ipc -i \"$id\" call -- lock togglePowerMenu"
                ];
                isolatedLockIpcProc.running = true;
            } else {
                inProcessLockScreen.togglePowerMenu();
            }
        }

        function prepareForNotificationPeek() {
            if (_isolatedLocked) {
                isolatedLockIpcProc.command = [
                    "sh", "-c",
                    "id=$(qs list -a -j 2>/dev/null | jq -r '[.[] | select((.alive // true) != false and (.dead // false) != true) | select(((.config_path // .configPath // .path // \"\") | endswith(\"/lock.qml\"))) | .id] | last // empty'); " +
                    "[ -n \"$id\" ] && qs ipc -i \"$id\" call -- lock peek 6"
                ];
                isolatedLockIpcProc.running = true;
            } else {
                inProcessLockScreen.prepareForNotificationPeek();
            }
        }

        Timer {
            id: lockSpawnGuardTimer
            interval: 1500
            repeat: false
            onTriggered: {
                if (lockScreen._isolatedSpawning) {
                    if (isolatedLockProc.running) {
                        lockScreen._isolatedSpawning = false;
                    } else {
                        lockScreen._fallbackInProcess();
                    }
                }
            }
        }

        Timer {
            id: isolatedLockStopTimer
            interval: 2000
            repeat: false
            onTriggered: {
                if (lockScreen._unlockRequested) {
                    isolatedLockUnlockProc.running = false;
                    lockScreen._finishIsolatedUnlock();
                }
            }
        }

        Process {
            id: lockSnapshotWriteProc
        }

        Process {
            id: isolatedLockIpcProc
        }

        Process {
            id: isolatedLockUnlockProc
            onExited: function() {
                if (lockScreen._unlockRequested) {
                    lockScreen._finishIsolatedUnlock();
                }
            }
        }

        Process {
            id: isolatedLockProc
            onExited: function(code, status) {
                const wasSpawning = lockScreen._isolatedSpawning;
                const wasUnlocking = lockScreen._unlockRequested;
                lockSpawnGuardTimer.stop();
                lockScreen._isolatedSpawning = false;
                if (wasUnlocking) {
                    lockScreen._finishIsolatedUnlock();
                    return;
                }
                if (wasSpawning && code !== 0) {
                    lockScreen._rearmRetryTimestamps = [];
                    lockScreen._fallbackInProcess();
                    return;
                }
                if (!lockScreen._isolatedLocked) {
                    return;
                }
                const hyprSig = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "";
                if (hyprSig.length > 0) {
                    CompositorAdapter.queryMonitorsJson(function(ok, text) {
                        if (!lockScreen._isolatedLocked || lockScreen._unlockRequested) {
                            return;
                        }
                        if (ok && DisplayModeModel.isHyprlandSessionLocked(text)) {
                            const now = Date.now();
                            const recent = lockScreen._rearmRetryTimestamps.filter(function(ts) {
                                return (now - ts) < 10000;
                            });
                            if (recent.length < 3) {
                                recent.push(now);
                                lockScreen._rearmRetryTimestamps = recent;
                                console.warn("pale-flint: isolated lock exited while Hyprland session is still locked; restarting (attempt " + recent.length + "/3)");
                                lockScreen._startIsolatedLock();
                            } else {
                                console.error("pale-flint: isolated lock exited repeatedly while locked; falling back to in-process LockScreen");
                                lockScreen._rearmRetryTimestamps = [];
                                lockScreen._fallbackInProcess();
                            }
                        } else {
                            lockScreen._rearmRetryTimestamps = [];
                            lockScreen._isolatedLocked = false;
                            lockScreen.lockReleased();
                        }
                    });
                    return;
                }
                lockScreen._rearmRetryTimestamps = [];
                lockScreen._isolatedLocked = false;
                lockScreen.lockReleased();
            }
        }

        LockScreen {
            id: inProcessLockScreen
            dpmsOff: root.dpmsOff
            mprisService: mprisSvc
            notificationService: notificationSvc
            clockCalendarService: clockCalSvc
            onLockEngaged: lockScreen.lockEngaged()
            onLockReleased: lockScreen.lockReleased()
            onUserInteracted: lockScreen.userInteracted()
        }

        onLockReleased: {
            root.dpmsOff = false;
            if (idleSvc.notificationPeekActive)
                idleSvc.cancelNotificationPeek(true);
            else
                idleSvc.markUserWake();
            CompositorAdapter.refreshState();
        }
        onUserInteracted: {
            if (idleSvc.notificationPeekActive) {
                idleSvc.cancelNotificationPeek(true);
            } else {
                idleSvc.markUserWake();
            }
        }
    }
}
