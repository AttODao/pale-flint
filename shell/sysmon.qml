//@ pragma AppId cc.attodao.PaleFlint.SystemMonitor
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Io
import "core"
import "core/Strings.js" as Strings
import "core/SysmonAppModel.js" as SysmonAppModel
import "services"
import "surfaces/sysmon"

// Standalone System Monitor & Storage Cleanup app entrypoint.
// Distinct Wayland app_id (cc.attodao.PaleFlint.SystemMonitor); exits cleanly on window close.
ShellRoot {
    id: root

    readonly property string _envInitialTab: String(Quickshell.env("PALE_FLINT_SYSMON_INITIAL_TAB") || "").trim().toLowerCase()
    property string activeTab: SysmonAppModel.isValidTab(_envInitialTab)
        ? _envInitialTab
        : SysmonAppModel.DEFAULT_TAB

    Component.onCompleted: {
        const homeDir = Quickshell.env("HOME") || "";
        Config.homeDir = homeDir;
        Config.systemLocale = Quickshell.env("LC_ALL") || Quickshell.env("LC_MESSAGES") || Quickshell.env("LANG") || "";
        const xdgConfig = Quickshell.env("XDG_CONFIG_HOME") || (homeDir ? (homeDir + "/.config") : "");
        const xdgState = Quickshell.env("XDG_STATE_HOME") || (homeDir ? (homeDir + "/.local/state") : "");

        const cfgPath = Quickshell.env("PALE_FLINT_CONFIG")
            || (xdgConfig ? (xdgConfig + "/pale-flint/config.json") : "");
        const stPath = Quickshell.env("PALE_FLINT_STATE")
            || (xdgState ? (xdgState + "/pale-flint/state.json") : "");
        Config.configurePaths(cfgPath, stPath);
    }

    FileView {
        id: configWatcher
        path: Config.configPath
        watchChanges: true
        printErrors: false
        onFileChanged: Config.reload()
    }

    FileView {
        id: stateWatcher
        path: Config.statePath
        watchChanges: true
        printErrors: false
        onFileChanged: Config.reload()
    }

    function _applyTab(tab) {
        const t = String(tab || "").trim().toLowerCase();
        if (t.length > 0 && SysmonAppModel.isValidTab(t)) {
            root.activeTab = t;
            sysmonSvc.activeTab = t;
        }
    }

    DaemonClient {
        id: sysmonDaemonClient
        subscribedTopics: []
    }

    SysmonAppService {
        id: sysmonSvc
        daemonClient: sysmonDaemonClient
        active: true
        activeTab: root.activeTab
    }

    IpcHandler {
        target: "sysmon"

        function open(tab: string): void {
            root._applyTab(tab);
            sysmonWin.visible = true;
            sysmonWin.requestActivate();
        }

        function toggle(tab: string): void {
            const t = String(tab || "").trim().toLowerCase();
            if (t.length > 0 && SysmonAppModel.isValidTab(t) && t !== root.activeTab) {
                root._applyTab(t);
                sysmonWin.visible = true;
                sysmonWin.requestActivate();
                return;
            }
            Qt.quit();
        }

        function close(): void {
            Qt.quit();
        }
    }

    FloatingWindow {
        id: sysmonWin
        title: Strings.t("sysmon.windowTitle", Config.locale)
        implicitWidth: Profile.isTablet ? 1180 : 1080
        implicitHeight: Profile.isTablet ? 780 : 740
        minimumSize: Qt.size(340, 460)
        color: Theme.flintBase
        visible: true

        property bool _seenVisible: false

        onClosed: Qt.quit()

        onVisibleChanged: {
            if (visible) {
                _seenVisible = true;
            } else if (_seenVisible) {
                Qt.quit();
            }
        }

        SysmonAppView {
            id: sysmonView
            anchors.fill: parent
            service: sysmonSvc
            activeTab: root.activeTab
            onTabSelected: function(tabId) {
                root.activeTab = tabId;
                sysmonSvc.activeTab = tabId;
            }
            onCloseRequested: Qt.quit()
        }
    }
}
