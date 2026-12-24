// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls
import PaleFlint.Native 1.0
import core 1.0
import surfaces.clockcalendar 1.0

ApplicationWindow {
    id: win

    title: Strings.t("clockCal.windowTitle", Config.locale)
    width: Profile.isTablet ? 1184 : 1184
    height: Profile.isTablet ? 784 : 760
    minimumWidth: 340
    minimumHeight: 480
    color: Theme.flintBase
    visible: true

    Timer {
        interval: 1000
        repeat: true
        running: win.visible
        onTriggered: clockView.nowUtcMs = Date.now()
    }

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

        const initRoute = String(AppHost.initialArg || "").trim();
        if (initRoute.length > 0) {
            _handleIncomingArg(initRoute);
        }
    }

    function _handleIncomingArg(arg) {
        const s = String(arg || "").trim();
        if (!s) return;
        if (s.indexOf("ics:") === 0) {
            const p = s.slice(4).trim();
            if (p.length > 0) {
                clockView.openIcsImportDialog(p);
            }
            return;
        }
        clockView.applyRoute(s);
    }

    onClosing: function() {
        clockView.setStandBy(false);
        AppHost.quit();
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
        subscribedTopics: [
            "clock.tick",
            "clock.statusChanged",
            "clock.alarmRinging",
            "clock.alarmMissed",
            "clock.timerExpired",
            "clock.focusPhaseChanged",
            "calendar.eventsChanged",
            "calendar.syncStateChanged",
            "calendar.reminderFired"
        ]
    }

    NativeClockCalendarService {
        id: clockSvc
        objectName: "nativeClockCalendarService"
        daemonBridge: daemonBridge
    }

    Connections {
        target: AppHost
        function onOpenRequested(arg) {
            win._handleIncomingArg(arg);
            win.visible = true;
            win.raise();
            win.requestActivate();
        }
        function onToggleRequested(arg) {
            if (String(arg || "").trim().length > 0) {
                win._handleIncomingArg(arg);
                win.visible = true;
                win.raise();
                win.requestActivate();
                return;
            }
            if (win.visible) {
                clockView.setStandBy(false);
                AppHost.quit();
            } else {
                win.visible = true;
                win.raise();
                win.requestActivate();
            }
        }
        function onCloseRequested() {
            clockView.setStandBy(false);
            AppHost.quit();
        }
    }

    // Desktop keyboard shortcuts (Ctrl+1..5, Ctrl+N, M/W/D/A, T, I, F11, Esc, Space, L, R, +)
    Shortcut { sequence: "Ctrl+1"; onActivated: clockView.activeTab = "calendar" }
    Shortcut { sequence: "Ctrl+2"; onActivated: clockView.activeTab = "world" }
    Shortcut { sequence: "Ctrl+3"; onActivated: clockView.activeTab = "alarms" }
    Shortcut { sequence: "Ctrl+4"; onActivated: clockView.activeTab = "timers" }
    Shortcut { sequence: "Ctrl+5"; onActivated: clockView.activeTab = "stopwatch" }
    Shortcut { sequence: "Ctrl+N"; onActivated: clockView.openNewEvent("14:00", "15:00") }
    Shortcut { sequence: "M"; enabled: clockView.activeDialog.length === 0; onActivated: if (clockView.activeTab === "calendar") clockView.calendarSubView = "month" }
    Shortcut { sequence: "W"; enabled: clockView.activeDialog.length === 0; onActivated: if (clockView.activeTab === "calendar") clockView.calendarSubView = "week" }
    Shortcut { sequence: "D"; enabled: clockView.activeDialog.length === 0; onActivated: if (clockView.activeTab === "calendar") clockView.calendarSubView = "day" }
    Shortcut { sequence: "A"; enabled: clockView.activeDialog.length === 0; onActivated: if (clockView.activeTab === "calendar") clockView.calendarSubView = "agenda" }
    Shortcut { sequence: "T"; enabled: clockView.activeDialog.length === 0; onActivated: if (clockView.activeTab === "calendar") clockView.applyRoute("calendar/month?date=" + clockView.todayKey) }
    Shortcut { sequence: "I"; enabled: clockView.activeDialog.length === 0; onActivated: if (clockView.activeTab === "calendar") clockView.showInspector = !clockView.showInspector }
    Shortcut { sequence: "F11"; onActivated: clockView.setStandBy(!clockView.standByActive) }
    Shortcut { sequence: "Esc"; onActivated: { if (clockView.activeDialog.length > 0) clockView.activeDialog = ""; else if (clockView.standByActive) clockView.setStandBy(false); } }
    Shortcut { sequence: "Space"; enabled: clockView.activeDialog.length === 0; onActivated: if (clockView.activeTab === "stopwatch") clockSvc.controlStopwatch(clockSvc.stopwatch.running ? "stop" : "start") }
    Shortcut { sequence: "L"; enabled: clockView.activeDialog.length === 0; onActivated: if (clockView.activeTab === "stopwatch") clockSvc.controlStopwatch("lap") }
    Shortcut { sequence: "R"; enabled: clockView.activeDialog.length === 0; onActivated: if (clockView.activeTab === "stopwatch") clockSvc.controlStopwatch("reset") }
    Shortcut { sequence: "+"; enabled: clockView.activeDialog.length === 0; onActivated: if (clockView.activeTab === "timers" && clockSvc.timers.length > 0) clockSvc.controlTimer(clockSvc.timers[0].id, "add60s") }

    ClockCalendarView {
        id: clockView
        objectName: "clockCalendarView"
        anchors.fill: parent
        service: clockSvc
        onCloseRequested: {
            clockView.setStandBy(false);
            AppHost.quit();
        }
    }
}
