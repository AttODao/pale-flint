import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    signal panelToggleRequested(string name)
    signal panelOpenRequested(string name, string tab)
    signal panelCloseRequested(string name)
    signal launcherOpenRequested(string mode)
    signal dockActionRequested(string action)
    signal barActionRequested(string action)
    signal homeShowRequested()
    signal sessionActionRequested(string action)
    signal monitorsActionRequested(string action)
    signal audioActionRequested(string action)
    signal brightnessActionRequested(string action)
    signal mediaActionRequested(string action)
    signal recorderActionRequested(string action)
    signal screenshotActionRequested(string mode)
    signal switcherActionRequested(string action)
    signal oskActionRequested(string action)
    signal profileSetRequested(string mode)
    signal themeActionRequested(string mode)
    signal windowActionRequested(string action)
    signal windowSplitRatioRequested(string ratioSpec)
    signal windowSnapCornerRequested(string cornerSpec)
    signal tabletModeRequested(string mode)
    signal tabletGameModeRequested(string mode)
    signal workspaceActionRequested(string action, int workspaceId)
    signal slideOverActionRequested(string action, string arg)
    signal noteActionRequested(string action, string text)
    signal displayHzRequested(string rateSpec)
    signal displayExtraDimRequested(string action, string arg)
    signal powerChargeLimitRequested(string action, string arg)
    signal windowPreviewRequested(string zone)

    // Convenience methods so internal surfaces can invoke the same IPC contract.
    function homeShow() { root.homeShowRequested(); }
    function sessionLock() { root.sessionActionRequested("lock"); }
    function dockAction(action) { root.dockActionRequested(action); }
    function barAction(action) { root.barActionRequested(action); }
    function panelToggle(name) { root.panelToggleRequested(name); }
    function panelOpen(name, tab) { root.panelOpenRequested(name, tab || ""); }
    function panelClose(name) { root.panelCloseRequested(name || ""); }
    function launcherOpen(mode) { root.launcherOpenRequested(mode || "apps"); }
    function switcherAction(action) { root.switcherActionRequested(action); }

    IpcHandler {
        target: "panel"
        function toggle(name: string): void { root.panelToggleRequested(name); }
        function open(name: string, tab: string): void { root.panelOpenRequested(name, tab); }
        function close(name: string): void { root.panelCloseRequested(name); }
    }

    IpcHandler {
        target: "launcher"
        function open(mode: string): void { root.launcherOpenRequested(mode || "apps"); }
    }

    IpcHandler {
        target: "dock"
        function peek(): void { root.dockActionRequested("peek"); }
        function show(): void { root.dockActionRequested("show"); }
        function hide(): void { root.dockActionRequested("hide"); }
        function toggle(): void { root.dockActionRequested("toggle"); }
    }

    IpcHandler {
        target: "bar"
        function peek(): void { root.barActionRequested("peek"); }
        function hide(): void { root.barActionRequested("hide"); }
        function toggle(): void { root.barActionRequested("toggle"); }
    }

    IpcHandler {
        target: "home"
        function show(): void { root.homeShowRequested(); }
    }

    IpcHandler {
        target: "session"
        function lock(): void { root.sessionActionRequested("lock"); }
    }

    IpcHandler {
        target: "monitors"
        function on(): void { root.monitorsActionRequested("on"); }
        function off(): void { root.monitorsActionRequested("off"); }
        function toggle(): void { root.monitorsActionRequested("toggle"); }
    }

    IpcHandler {
        target: "audio"
        function up(): void { root.audioActionRequested("up"); }
        function down(): void { root.audioActionRequested("down"); }
        function mute(): void { root.audioActionRequested("mute"); }
        function micMute(): void { root.audioActionRequested("mic-mute"); }
    }

    IpcHandler {
        target: "brightness"
        function up(): void { root.brightnessActionRequested("up"); }
        function down(): void { root.brightnessActionRequested("down"); }
    }

    IpcHandler {
        target: "media"
        function toggle(): void { root.mediaActionRequested("toggle"); }
        function next(): void { root.mediaActionRequested("next"); }
        function prev(): void { root.mediaActionRequested("prev"); }
    }

    IpcHandler {
        target: "recorder"
        function toggle(): void { root.recorderActionRequested("toggle"); }
    }

    IpcHandler {
        target: "screenshot"
        function region(): void { root.screenshotActionRequested("region"); }
        function annotate(): void { root.screenshotActionRequested("annotate"); }
        function fullscreen(): void { root.screenshotActionRequested("fullscreen"); }
        function previewDismiss(): void { root.screenshotActionRequested("preview-dismiss"); }
    }

    IpcHandler {
        target: "switcher"
        function hold(): void { root.switcherActionRequested("hold"); }
        function next(): void { root.switcherActionRequested("next"); }
        function prev(): void { root.switcherActionRequested("prev"); }
        function confirm(): void { root.switcherActionRequested("confirm"); }
        function mruNext(): void { root.switcherActionRequested("mru-next"); }
        function mruPrev(): void { root.switcherActionRequested("mru-prev"); }
    }

    IpcHandler {
        target: "osk"
        function toggle(): void { root.oskActionRequested("toggle"); }
        function show(): void { root.oskActionRequested("show"); }
        function hide(): void { root.oskActionRequested("hide"); }
        function split(): void { root.oskActionRequested("split"); }
    }

    IpcHandler {
        target: "profile"
        function set(mode: string): void {
            Profile.setConvergenceOverride(mode);
            root.profileSetRequested(mode);
        }
    }

    IpcHandler {
        target: "theme"
        function toggle(): void {
            Theme.toggleMode();
            root.themeActionRequested(Theme.mode);
        }
        function dark(): void {
            Theme.setMode("dark");
            root.themeActionRequested("dark");
        }
        function light(): void {
            Theme.setMode("light");
            root.themeActionRequested("light");
        }
    }

    IpcHandler {
        target: "window"
        function float(): void { root.windowActionRequested("float"); }
        function maximize(): void { root.windowActionRequested("maximize"); }
        function split(): void { root.windowActionRequested("split"); }
        function splitRatio(ratio: string): void { root.windowSplitRatioRequested(ratio || "cycle"); }
        function splitSwap(): void { root.windowActionRequested("split-swap"); }
        function snapCorner(corner: string): void { root.windowSnapCornerRequested(corner || "next"); }
        function stash(): void { root.windowActionRequested("stash"); }
        function unstash(): void { root.windowActionRequested("unstash"); }
        function preview(zone: string): void { root.windowPreviewRequested(zone || "maximize"); }
    }

    IpcHandler {
        target: "tablet"
        function mode(mode: string): void {
            Profile.setTabletDisplayMode(mode);
            root.tabletModeRequested(Profile.tabletDisplayMode);
        }
        function gameMode(mode: string): void {
            root.tabletGameModeRequested(mode || "toggle");
        }
    }

    IpcHandler {
        target: "workspace"
        function focus(id: int): void { root.workspaceActionRequested("focus", id); }
        function next(): void { root.workspaceActionRequested("next", 0); }
        function prev(): void { root.workspaceActionRequested("prev", 0); }
    }

    IpcHandler {
        target: "slideover"
        function toggle(): void { root.slideOverActionRequested("toggle", ""); }
        function show(): void { root.slideOverActionRequested("show", ""); }
        function hide(): void { root.slideOverActionRequested("hide", ""); }
        function attach(address: string): void { root.slideOverActionRequested("attach", address || ""); }
        function detach(address: string): void { root.slideOverActionRequested("detach", address || ""); }
        function next(): void { root.slideOverActionRequested("next", ""); }
        function prev(): void { root.slideOverActionRequested("prev", ""); }
        function edge(side: string): void { root.slideOverActionRequested("edge", side || "toggle"); }
    }

    IpcHandler {
        target: "note"
        function toggle(): void { root.noteActionRequested("toggle", ""); }
        function open(): void { root.noteActionRequested("open", ""); }
        function close(): void { root.noteActionRequested("close", ""); }
        function append(text: string): void { root.noteActionRequested("append", text || ""); }
    }

    IpcHandler {
        target: "display"
        function hz(rateSpec: string): void { root.displayHzRequested(rateSpec || "cycle"); }
        function extraDim(action: string, arg: string): void { root.displayExtraDimRequested(action || "toggle", arg || ""); }
    }

    IpcHandler {
        target: "power"
        function chargeLimit(action: string, arg: string): void { root.powerChargeLimitRequested(action || "toggle", arg || ""); }
    }
}
