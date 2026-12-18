import QtQuick
import Quickshell
import Quickshell.Io
import "core"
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
        if (!ws || !Array.isArray(wins)) return true;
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

    Component.onCompleted: {
        const homeDir = Quickshell.env("HOME") || "";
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
    }

    Process {
        id: atomicWriteProc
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
        id: audioService
        onOsdRequested: function(icon, label, value, muted, showBar) {
            osdOverlay.show(icon, label, value, muted, showBar);
        }
    }

    BrightnessService {
        id: brightnessService
        onOsdRequested: function(icon, label, value, muted, showBar) {
            osdOverlay.show(icon, label, value, muted, showBar);
        }
    }

    MprisService {
        id: mprisService
        onOsdRequested: function(icon, label, value, muted, showBar) {
            osdOverlay.show(icon, label, value, muted, showBar);
        }
    }

    PowerService {
        id: powerService
    }

    NotificationService {
        id: notificationService
        fullscreenSuppress: root.activeWindowFullscreen
    }

    PolkitService {
        id: polkitService
    }

    // ==================== IPC ROUTER ====================
    IpcRouter {
        id: ipcRouter

        onPanelToggleRequested: function(name) {
            if (name === "session") {
                sessionMenu.toggle();
            }
        }

        onPanelOpenRequested: function(name, tab) {
            if (name === "session") {
                sessionMenu.open();
            }
        }

        onDockActionRequested: function(action) {
            dock.handleAction(action);
        }

        onHomeShowRequested: {
            dock.handleAction("hide");
            sessionMenu.close();
            CompositorAdapter.focusWorkspace(1);
        }

        onSessionActionRequested: function(action) {
            if (action === "menu") {
                sessionMenu.open();
            }
        }

        onMonitorsActionRequested: function(action) {
            if (action === "on") CompositorAdapter.setMonitorPower("", true);
            else if (action === "off") CompositorAdapter.setMonitorPower("", false);
            else if (action === "toggle") CompositorAdapter.layoutCommand("dpms-toggle");
        }

        onAudioActionRequested: function(action) {
            audioService.handleAction(action);
        }

        onBrightnessActionRequested: function(action) {
            brightnessService.handleAction(action);
        }

        onMediaActionRequested: function(action) {
            mprisService.handleAction(action);
        }

        onOskActionRequested: function(action) {
            CompositorAdapter.oskCommand(action);
        }
    }

    // ==================== CORE SURFACES ====================
    StatusBar {
        id: statusBar
        audioService: audioService
        mprisService: mprisService
        powerService: powerService
        notificationService: notificationService
        isHomeVisible: root.isHomeVisible

        onLauncherRequested: ipcRouter.launcherOpenRequested("apps")
        onCalendarRequested: ipcRouter.panelOpen("control-center", "calendar")
        onNotificationsRequested: ipcRouter.panelToggle("notifications")
        onQuickSettingsRequested: ipcRouter.panelToggle("quick-settings")
        onControlCenterRequested: ipcRouter.panelToggle("control-center")
        onSessionMenuRequested: sessionMenu.toggle()
        onAttosJobsRequested: ipcRouter.panelToggle("attos-jobs")
        onHomeRequested: ipcRouter.homeShow()
        onHotCornerTriggered: function(action) {
            if (action === "launcher") {
                ipcRouter.launcherOpenRequested("apps");
            } else {
                ipcRouter.panelToggle(action);
            }
        }
    }

    Dock {
        id: dock
        notificationService: notificationService
        isHomeVisible: root.isHomeVisible
    }

    NavBar {
        id: navBar
        onHomeRequested: ipcRouter.homeShow()
        onRecentsRequested: ipcRouter.panelToggle("recents")
        onDockPeekRequested: ipcRouter.dockAction("toggle")
    }

    NotificationToasts {
        id: notificationToasts
        notificationService: notificationService
    }

    OsdOverlay {
        id: osdOverlay
    }

    PolkitDialog {
        id: polkitDialog
        polkitService: polkitService
    }

    SessionMenu {
        id: sessionMenu
        onSessionLockRequested: ipcRouter.sessionLock()
    }
}
