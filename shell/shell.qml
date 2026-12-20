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
import "compositor"
import "components"
import "services"
import "surfaces"

ShellRoot {
    id: root

    // Home is visible on tablet when HomeScreen is enabled and the active workspace has no windows.
    readonly property bool isHomeVisible: {
        if (!Profile.homeScreenEnabled) return false;
        const ws = CompositorAdapter.activeWorkspace;
        const wins = CompositorAdapter.toplevels;
        if (!ws || !wins || typeof wins === "string" || typeof wins.length !== "number") return true;
        for (let i = 0; i < wins.length; i++) {
            if (wins[i] && wins[i].workspaceId === ws.id) {
                return false;
            }
        }
        return true;
    }

    // Active fullscreen window suppresses non-critical notification toasts.
    readonly property bool activeWindowFullscreen: !!(CompositorAdapter.activeToplevel
        && CompositorAdapter.activeToplevel.fullscreen)

    // Tracks display DPMS-off state for BackgroundAudioService muting.
    property bool dpmsOff: false
    property string _lockRestoreBuf: ""

    // MRU window address order for bottom gesture pill quick app switching.
    property var mruOrder: []

    function _recordActiveMru() {
        const cur = CompositorAdapter.activeToplevel;
        if (!cur || !cur.address) return;
        root.mruOrder = QuickSwitch.recordFocus(root.mruOrder, String(cur.address));
    }

    Component.onCompleted: {
        const homeDir = Quickshell.env("HOME") || "";
        Config.homeDir = homeDir;
        const xdgConfig = Quickshell.env("XDG_CONFIG_HOME") || (homeDir ? (homeDir + "/.config") : "");
        const xdgState = Quickshell.env("XDG_STATE_HOME") || (homeDir ? (homeDir + "/.local/state") : "");

        const cfgPath = Quickshell.env("PALE_FLINT_CONFIG")
            || (xdgConfig ? (xdgConfig + "/pale-flint/config.json") : "");
        const stPath = Quickshell.env("PALE_FLINT_STATE")
            || (xdgState ? (xdgState + "/pale-flint/state.json") : "");
        Config.configurePaths(cfgPath, stPath);

        const compBackend = Quickshell.env("PALE_FLINT_COMPOSITOR") || "hyprland";
        const adapter = CompositorAdapter.selectBackend(compBackend);
        if (compBackend === "mock" && adapter) {
            const fixturePath = Quickshell.env("PALE_FLINT_FIXTURE") || "";
            if (fixturePath.length > 0) {
                adapter.loadFixture(fixturePath);
            }
        }

        const futabaPath = Quickshell.env("PALE_FLINT_FUTABA_COLORS")
            || (xdgConfig ? (xdgConfig + "/futaba/colors.conf") : "");
        futabaSync.outputPath = futabaPath;

        const hyprSig = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "";
        if (hyprSig.length > 0 && !lockScreen.locked) {
            root._lockRestoreBuf = "";
            lockRestoreCheckProc.running = true;
        }
    }

    Process {
        id: atomicWriteProc
    }

    Process {
        id: lockRestoreCheckProc
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            onStreamFinished: root._lockRestoreBuf = text
        }
        onExited: function(code) {
            const buf = root._lockRestoreBuf;
            root._lockRestoreBuf = "";
            if (code === 0 && !lockScreen.locked && DisplayModeModel.isHyprlandSessionLocked(buf)) {
                console.log("pale-flint: detected active Hyprland session lock on startup; restoring LockScreen");
                lockScreen.lock();
            }
        }
    }

    FutabaSync {
        id: futabaSync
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

    PowerService {
        id: powerSvc
    }

    SysmonService {
        id: sysmonSvc
        active: !Profile.isTablet && SysmonModel.isSysmonEnabledInBar(Config.bar)
    }

    NotificationService {
        id: notificationSvc
        fullscreenSuppress: root.activeWindowFullscreen || gameModeSvc.suppressToasts
    }

    PolkitService {
        id: polkitSvc
    }

    AppRegistry {
        id: appRegistrySvc
        tabletWindowService: tabletWindowSvc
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
    }

    CustomTileService {
        id: customTileSvc
    }

    ClipboardService {
        id: clipboardSvc
    }

    TabletWindowService {
        id: tabletWindowSvc
    }

    SensorService {
        id: sensorSvc
        suspended: lockScreen.locked
    }

    ConvergenceService {
        id: convergenceSvc
    }

    DroidloomService {
        id: droidloomSvc
        appRegistry: appRegistrySvc
        notificationService: notificationSvc
    }

    GameModeService {
        id: gameModeSvc
        onDoubleSwipeArmed: function(action, hintText) {
            osdOverlay.show("󰊗", hintText, 0, false, false);
        }
    }

    OskAutoService {
        id: oskAutoSvc
        suppressed: lockScreen.locked
            || recentsOverview.active
            || (root.isHomeVisible
                && !launcher.active
                && !quickSettingsShade.active
                && !quickNotePanel.active
                && !settingsPanel.active)
    }

    SlideOverService {
        id: slideOverSvc
        tabletWindowService: tabletWindowSvc
    }

    QuickNoteService {
        id: quickNoteSvc
    }

    DisplayModeService {
        id: displayModeSvc
    }

    ChargeLimitService {
        id: chargeLimitSvc
    }

    // ==================== WAVE 5 SERVICES ====================
    IdleService {
        id: idleSvc
        locked: lockScreen.locked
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

    AttosJobsService {
        id: attosJobsSvc
        onAutoOpenRequested: {
            root.closeAllOverlays("attos-jobs");
            attosJobsPanel.open();
        }
    }

    CalDavService {
        id: calDavSvc
    }

    TailscaleService {
        id: tailscaleSvc
    }

    RecorderService {
        id: recorderSvc
    }

    ScreenshotService {
        id: screenshotSvc
    }

    Connections {
        target: CompositorAdapter
        function onAdapterReady() {
            Profile.isPortrait = CompositorAdapter.isPortrait(null);
            root._recordActiveMru();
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
    }

    function hasAnyOverlayOpen() {
        return !!(launcher.active
            || controlCenter.active
            || notificationShade.active
            || quickSettingsShade.active
            || clipboardPanel.active
            || recentsOverview.active
            || windowSwitcher.active
            || settingsPanel.active
            || sessionMenu.active
            || attosJobsPanel.active
            || tailscalePopup.active
            || quickNotePanel.active);
    }

    function closeAllOverlays(exceptName) {
        if (exceptName !== "launcher") launcher.close();
        if (exceptName !== "control-center") controlCenter.close();
        if (exceptName !== "notifications") notificationShade.close();
        if (exceptName !== "quick-settings") quickSettingsShade.close();
        if (exceptName !== "clipboard") clipboardPanel.close();
        if (exceptName !== "recents") recentsOverview.close();
        if (exceptName !== "switcher") windowSwitcher.close();
        if (exceptName !== "settings") settingsPanel.close();
        if (exceptName !== "session") sessionMenu.close();
        if (exceptName !== "attos-jobs") attosJobsPanel.close();
        if (exceptName !== "tailscale") tailscalePopup.close();
        if (exceptName !== "quick-note") quickNotePanel.close();
    }

    function performPanelToggle(name, skipGameModeGuard) {
        const skipGuard = !!skipGameModeGuard;
        if (name === "launcher") {
            const wasOpen = launcher.active;
            root.closeAllOverlays("launcher");
            if (wasOpen) launcher.close();
            else launcher.open("apps");
        } else if (name === "control-center") {
            const wasOpen = controlCenter.active;
            root.closeAllOverlays("control-center");
            if (wasOpen) controlCenter.close();
            else controlCenter.open("main");
        } else if (name === "calendar") {
            const wasOpen = controlCenter.active && controlCenter.activeTab === "calendar";
            root.closeAllOverlays("control-center");
            if (wasOpen) controlCenter.close();
            else controlCenter.open("calendar");
        } else if (name === "notifications") {
            const wasOpen = notificationShade.active;
            if (!wasOpen && !skipGuard && !gameModeSvc.checkEdgeGesture("panel:notifications")) return;
            root.closeAllOverlays("notifications");
            if (wasOpen) notificationShade.close();
            else notificationShade.open();
        } else if (name === "quick-settings") {
            const wasOpen = quickSettingsShade.active;
            if (!wasOpen && !skipGuard && !gameModeSvc.checkEdgeGesture("panel:quick-settings")) return;
            root.closeAllOverlays("quick-settings");
            if (wasOpen) quickSettingsShade.close();
            else quickSettingsShade.open();
        } else if (name === "clipboard") {
            const wasOpen = clipboardPanel.active;
            root.closeAllOverlays("clipboard");
            if (wasOpen) clipboardPanel.close();
            else clipboardPanel.open();
        } else if (name === "recents") {
            const wasOpen = recentsOverview.active;
            root.closeAllOverlays("recents");
            if (wasOpen) recentsOverview.close();
            else recentsOverview.open();
        } else if (name === "settings") {
            const wasOpen = settingsPanel.active;
            root.closeAllOverlays("settings");
            if (wasOpen) settingsPanel.close();
            else settingsPanel.open();
        } else if (name === "session") {
            const wasOpen = sessionMenu.active;
            root.closeAllOverlays("session");
            if (wasOpen) sessionMenu.close();
            else sessionMenu.open();
        } else if (name === "attos-jobs") {
            const wasOpen = attosJobsPanel.active;
            root.closeAllOverlays("attos-jobs");
            if (wasOpen) attosJobsPanel.close();
            else attosJobsPanel.open();
        } else if (name === "tailscale") {
            const wasOpen = tailscalePopup.active;
            root.closeAllOverlays("tailscale");
            if (wasOpen) tailscalePopup.close();
            else tailscalePopup.open();
        } else if (name === "quick-note") {
            const wasOpen = quickNotePanel.active;
            root.closeAllOverlays("quick-note");
            if (wasOpen) quickNotePanel.close();
            else quickNotePanel.open();
        } else if (name === "droidloom") {
            droidloomSvc.toggle();
        }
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
        }
    }

    // ==================== IPC ROUTER ====================
    IpcRouter {
        id: ipcRouter

        onPanelToggleRequested: function(name) {
            root.performPanelToggle(name, false);
        }

        onPanelOpenRequested: function(name, tab) {
            if (name === "launcher") {
                root.closeAllOverlays("launcher");
                launcher.open(tab || "apps");
            } else if (name === "control-center") {
                root.closeAllOverlays("control-center");
                controlCenter.open(tab || "main");
            } else if (name === "calendar") {
                root.closeAllOverlays("control-center");
                controlCenter.open("calendar");
            } else if (name === "notifications") {
                root.closeAllOverlays("notifications");
                notificationShade.open();
            } else if (name === "quick-settings") {
                root.closeAllOverlays("quick-settings");
                quickSettingsShade.open();
            } else if (name === "clipboard") {
                root.closeAllOverlays("clipboard");
                clipboardPanel.open();
            } else if (name === "recents") {
                root.closeAllOverlays("recents");
                recentsOverview.open();
            } else if (name === "settings") {
                root.closeAllOverlays("settings");
                settingsPanel.open();
            } else if (name === "session") {
                root.closeAllOverlays("session");
                sessionMenu.open();
            } else if (name === "attos-jobs") {
                root.closeAllOverlays("attos-jobs");
                attosJobsPanel.open();
            } else if (name === "tailscale") {
                root.closeAllOverlays("tailscale");
                tailscalePopup.open();
            } else if (name === "quick-note") {
                root.closeAllOverlays("quick-note");
                quickNotePanel.open();
            }
        }

        onPanelCloseRequested: function(name) {
            if (!name || name === "all") {
                root.closeAllOverlays("");
            } else if (name === "launcher") {
                launcher.close();
            } else if (name === "control-center" || name === "calendar") {
                controlCenter.close();
            } else if (name === "notifications") {
                notificationShade.close();
            } else if (name === "quick-settings") {
                quickSettingsShade.close();
            } else if (name === "clipboard") {
                clipboardPanel.close();
            } else if (name === "recents") {
                recentsOverview.close();
            } else if (name === "switcher") {
                windowSwitcher.close();
            } else if (name === "settings") {
                settingsPanel.close();
            } else if (name === "session") {
                sessionMenu.close();
            } else if (name === "attos-jobs") {
                attosJobsPanel.close();
            } else if (name === "tailscale") {
                tailscalePopup.close();
            } else if (name === "quick-note") {
                quickNotePanel.close();
            }
        }

        onLauncherOpenRequested: function(mode) {
            root.closeAllOverlays("launcher");
            launcher.open(mode || "apps");
        }

        onDockActionRequested: function(action) {
            if (action === "peek" && !gameModeSvc.checkEdgeGesture("dock:peek")) return;
            root.dispatchDockAction(action);
        }

        onBarActionRequested: function(action) {
            if (action === "peek" && !gameModeSvc.checkEdgeGesture("bar:peek")) return;
            root.dispatchBarAction(action);
        }

        onHomeShowRequested: {
            if (!gameModeSvc.checkEdgeGesture("home:show")) return;
            root.performHomeShow();
        }

        onSessionActionRequested: function(action) {
            if (action === "lock") {
                root.closeAllOverlays("");
                lockScreen.lock();
            } else if (action === "menu") {
                root.closeAllOverlays("session");
                sessionMenu.open();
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
            if (Profile.isTablet) {
                root.closeAllOverlays("recents");
                if (action === "confirm") recentsOverview.close();
                else recentsOverview.toggle();
            } else {
                root.closeAllOverlays("switcher");
                windowSwitcher.handleAction(action);
            }
        }

        onOskActionRequested: function(action) {
            oskAutoSvc.handleManualOskCommand(action);
            CompositorAdapter.oskCommand(action);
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

        onSlideOverActionRequested: function(action, arg) {
            if ((action === "toggle" || action === "show") && !slideOverSvc.visible && !gameModeSvc.checkEdgeGesture("slideover:show")) return;
            root.performSlideOverAction(action, arg);
        }

        onNoteActionRequested: function(action, text) {
            if (action === "toggle") {
                if (quickNotePanel.active) {
                    quickNotePanel.close();
                } else {
                    root.closeAllOverlays("quick-note");
                    quickNotePanel.open();
                }
            } else if (action === "open") {
                root.closeAllOverlays("quick-note");
                quickNotePanel.open();
            } else if (action === "close") {
                quickNotePanel.close();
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
    }

    // ==================== CORE SURFACES ====================
    WallpaperLayer {
        id: wallpaperLayer
    }

    readonly property bool anyShadeOpen: !!(notificationShade.active
        || quickSettingsShade.active
        || controlCenter.active)
    property bool anyStatusBarPeekActive: false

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
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].handleAction) {
                list[i].handleAction(action);
            }
        }
    }

    function dispatchBinding(bindingStr, skipGameModeGuard) {
        const skipGuard = !!skipGameModeGuard;
        const act = GestureBindings.resolveAction(bindingStr);
        if (!act || act.kind === "none") return;
        if (act.kind === "exec") {
            CompositorAdapter.execApp(act.command);
            return;
        }
        const target = act.target;
        const args = act.args || [];
        if (target === "panel") {
            const sub = args[0] || "toggle";
            const name = args[1] || "";
            if (sub === "open") ipcRouter.panelOpen(name, args[2] || "");
            else if (sub === "close") ipcRouter.panelClose(name);
            else root.performPanelToggle(name, skipGuard);
        } else if (target === "launcher") {
            const mode = (args[0] === "open") ? (args[1] || "apps") : (args[0] || "apps");
            ipcRouter.launcherOpenRequested(mode);
        } else if (target === "home") {
            if (skipGuard) root.performHomeShow();
            else ipcRouter.homeShow();
        } else if (target === "dock") {
            if (skipGuard) root.dispatchDockAction(args[0] || "toggle");
            else ipcRouter.dockAction(args[0] || "toggle");
        } else if (target === "bar") {
            if (skipGuard) root.dispatchBarAction(args[0] || "toggle");
            else ipcRouter.barAction(args[0] || "toggle");
        } else if (target === "note") {
            ipcRouter.noteActionRequested(args[0] || "toggle", args.slice(1).join(" "));
        } else if (target === "workspace") {
            const sub = args[0] || "next";
            if (sub === "focus" && args[1]) ipcRouter.workspaceActionRequested("focus", Number(args[1]));
            else ipcRouter.workspaceActionRequested(sub, 0);
        } else if (target === "screenshot") {
            ipcRouter.screenshotActionRequested(args[0] || "region");
        } else if (target === "recorder") {
            ipcRouter.recorderActionRequested(args[0] || "toggle");
        } else if (target === "slideover") {
            if (skipGuard) root.performSlideOverAction(args[0] || "toggle", args[1] || "");
            else ipcRouter.slideOverActionRequested(args[0] || "toggle", args[1] || "");
        } else if (target === "osk") {
            ipcRouter.oskActionRequested(args[0] || "toggle");
        } else if (target === "switcher") {
            ipcRouter.switcherAction(args[0] || "next");
        } else if (target === "session") {
            if (args[0] === "lock") ipcRouter.sessionLock();
            else ipcRouter.panelToggle("session");
        } else if (target === "audio") {
            ipcRouter.audioActionRequested(args[0] || "mute");
        } else if (target === "brightness") {
            ipcRouter.brightnessActionRequested(args[0] || "up");
        } else if (target === "media") {
            ipcRouter.mediaActionRequested(args[0] || "toggle");
        } else if (target === "monitors") {
            ipcRouter.monitorsActionRequested(args[0] || "toggle");
        } else if (target === "theme") {
            const mode = args[0] || "toggle";
            if (mode === "dark" || mode === "light") {
                Theme.setMode(mode);
            } else {
                Theme.toggleMode();
            }
            ipcRouter.themeActionRequested(Theme.mode);
        } else if (target === "profile") {
            const pMode = (args[0] === "set") ? (args[1] || "auto") : (args[0] || "auto");
            Profile.setConvergenceOverride(pMode);
            ipcRouter.profileSetRequested(pMode);
        } else if (target === "tablet") {
            const tSub = args[0] || "mode";
            if (tSub === "game-mode" || tSub === "gameMode") {
                ipcRouter.tabletGameModeRequested(args[1] || "toggle");
            } else {
                const tMode = args[1] || "toggle";
                Profile.setTabletDisplayMode(tMode);
                ipcRouter.tabletModeRequested(Profile.tabletDisplayMode);
            }
        } else if (target === "display") {
            const dSub = args[0] || "hz";
            if (dSub === "extra-dim" || dSub === "extraDim") {
                ipcRouter.displayExtraDimRequested(args[1] || "toggle", args[2] || "");
            } else {
                ipcRouter.displayHzRequested(args[1] || "cycle");
            }
        } else if (target === "power") {
            const pSub = args[0] || "charge-limit";
            if (pSub === "charge-limit" || pSub === "chargeLimit") {
                ipcRouter.powerChargeLimitRequested(args[1] || "toggle", args[2] || "");
            }
        } else if (target === "window") {
            const wSub = args[0] || "float";
            if (wSub === "split-ratio" || wSub === "splitRatio") {
                ipcRouter.windowSplitRatioRequested(args[1] || "cycle");
            } else if (wSub === "snap-corner" || wSub === "snapCorner") {
                ipcRouter.windowSnapCornerRequested(args[1] || "next");
            } else if (wSub === "preview") {
                ipcRouter.windowPreviewRequested(args[1] || "maximize");
            } else {
                ipcRouter.windowActionRequested(wSub);
            }
        }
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
            attosJobsCount: attosJobsSvc.count
            attosJobsPreparingForShutdown: attosJobsSvc.preparingForShutdown
            recordingActive: recorderSvc.recording
            recordingElapsedText: recorderSvc.elapsedText
            tailscaleConnected: tailscaleSvc.connected
            isHomeVisible: root.isHomeVisible
            anyShadeOpen: root.anyShadeOpen
            onTabletPeekActiveChanged: root._syncStatusBarPeekState()

            onLauncherRequested: ipcRouter.launcherOpenRequested("apps")
            onCalendarRequested: ipcRouter.panelOpen("control-center", "calendar")
            onNotificationsRequested: ipcRouter.panelToggle("notifications")
            onQuickSettingsRequested: ipcRouter.panelToggle("quick-settings")
            onControlCenterRequested: ipcRouter.panelToggle("control-center")
            onSystemTabRequested: ipcRouter.panelOpen("control-center", "system")
            onClipboardRequested: ipcRouter.panelToggle("clipboard")
            onSessionMenuRequested: sessionMenu.toggle()
            onAttosJobsRequested: ipcRouter.panelToggle("attos-jobs")
            onTailscaleRequested: ipcRouter.panelToggle("tailscale")
            onRecorderToggleRequested: recorderSvc.toggle()
            onHomeRequested: root.performHomeShow()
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
            onPeekRequested: root.dispatchBarAction("peek")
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
            onLauncherRequested: ipcRouter.launcherOpenRequested("apps")
        }
    }

    HomeScreen {
        id: homeScreen
        appRegistry: appRegistrySvc
        mprisService: mprisSvc
        powerService: powerSvc
        notificationService: notificationSvc
        calendarEvents: calDavSvc.events
        tailscaleConnected: tailscaleSvc.connected
        attosJobsRunning: attosJobsSvc.count
        isHomeVisible: root.isHomeVisible
        onCalendarRequested: ipcRouter.panelOpen("control-center", "calendar")
        onNotificationsRequested: ipcRouter.panelToggle("notifications")
        onAttosJobsRequested: ipcRouter.panelToggle("attos-jobs")
    }

    FreeformHeader {
        id: freeformHeader
        tabletWindowService: tabletWindowSvc
        isHomeVisible: root.isHomeVisible
    }

    FreeformStashTab {
        id: freeformStashTab
        tabletWindowService: tabletWindowSvc
        appRegistry: appRegistrySvc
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

        function showZone(zone, ratio) {
            const ov = _targetOverlay();
            return ov ? ov.showZone(zone, ratio) : false;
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

    PolkitDialog {
        id: polkitDialog
        polkitService: polkitSvc
    }

    SessionMenu {
        id: sessionMenu
        onSessionLockRequested: ipcRouter.sessionLock()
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

    ControlCenter {
        id: controlCenter
        audioService: audioSvc
        brightnessService: brightnessSvc
        powerService: powerSvc
        networkService: networkSvc
        bluetoothService: bluetoothSvc
        notificationService: notificationSvc
        displayModeService: displayModeSvc
        chargeLimitService: chargeLimitSvc
        extraDimOverlay: extraDimSvc
        customTileService: customTileSvc
        oskAutoService: oskAutoSvc
        calendarEvents: calDavSvc.events
        tailscaleConnected: tailscaleSvc.connected
        recordingActive: recorderSvc.recording
        onSessionLockRequested: ipcRouter.sessionLock()
        onSessionMenuRequested: ipcRouter.panelOpen("session", "")
        onSettingsRequested: ipcRouter.panelOpen("settings", "")
        onClipboardRequested: ipcRouter.panelOpen("clipboard", "")
        onRecorderToggleRequested: ipcRouter.recorderActionRequested("toggle")
        onTailscaleRequested: ipcRouter.panelToggle("tailscale")
        onQuickNoteRequested: ipcRouter.panelToggle("quick-note")
    }

    ClipboardPanel {
        id: clipboardPanel
        clipboardService: clipboardSvc
    }

    QuickNotePanel {
        id: quickNotePanel
        quickNoteService: quickNoteSvc
        oskAutoService: oskAutoSvc
    }

    NotificationShade {
        id: notificationShade
        notificationService: notificationSvc
        mprisService: mprisSvc
        onSwitchToQuickSettings: ipcRouter.panelOpen("quick-settings", "")
    }

    QuickSettingsShade {
        id: quickSettingsShade
        audioService: audioSvc
        brightnessService: brightnessSvc
        networkService: networkSvc
        bluetoothService: bluetoothSvc
        powerService: powerSvc
        notificationService: notificationSvc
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
        onSwitchToNotifications: ipcRouter.panelOpen("notifications", "")
        onTailscaleRequested: ipcRouter.panelToggle("tailscale")
        onDroidloomRequested: ipcRouter.panelToggle("droidloom")
        onClipboardRequested: ipcRouter.panelOpen("clipboard", "")
        onQuickNoteRequested: ipcRouter.panelToggle("quick-note")
        onRecorderToggleRequested: ipcRouter.recorderActionRequested("toggle")
        onSettingsRequested: ipcRouter.panelOpen("settings", "")
        onSessionLockRequested: ipcRouter.sessionLock()
        onSessionMenuRequested: ipcRouter.panelOpen("session", "")
    }

    RecentsOverview {
        id: recentsOverview
        appRegistry: appRegistrySvc
        tabletWindowService: tabletWindowSvc
        slideOverService: slideOverSvc
        onHomeReturnRequested: root.performHomeShow()
    }

    WindowSwitcher {
        id: windowSwitcher
        appRegistry: appRegistrySvc
    }

    SettingsPanel {
        id: settingsPanel
        notificationService: notificationSvc
        oskAutoService: oskAutoSvc
        displayModeService: displayModeSvc
        chargeLimitService: chargeLimitSvc
        extraDimOverlay: extraDimSvc
    }

    // ==================== WAVE 5 SURFACES ====================
    AttosJobsPanel {
        id: attosJobsPanel
        attosJobsService: attosJobsSvc
    }

    TailscalePopup {
        id: tailscalePopup
        tailscaleService: tailscaleSvc
    }

    LockScreen {
        id: lockScreen
        mprisService: mprisSvc
        notificationService: notificationSvc
        onLockReleased: root.dpmsOff = false
    }
}
