//@ pragma AppId cc.attodao.PaleFlint.Files
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Io
import "core"
import "core/Strings.js" as Strings
import "services"
import "surfaces/files"

// Standalone File Browser, Archive Manager, Network Shares & OpenCloud Client entrypoint.
// Distinct Wayland app_id (cc.attodao.PaleFlint.Files); exits cleanly on window close while
// pale-flint-files-sync.service continues running independently in the background.
ShellRoot {
    id: root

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

    DaemonClient {
        id: daemonClient
        subscribedTopics: ["files.job", "files.sync_state"]
    }

    FilesAppService {
        id: filesSvc
        active: true
        daemonClient: daemonClient
    }

    IpcHandler {
        target: "files"

        function open(targetPath: string): void {
            const p = String(targetPath || "").trim();
            if (p.length > 0) {
                filesSvc.navigateTo(p, true);
            }
            filesWin.visible = true;
            filesWin.requestActivate();
        }

        function toggle(targetPath: string): void {
            const p = String(targetPath || "").trim();
            if (p.length > 0 && p !== filesSvc.currentUri) {
                filesSvc.navigateTo(p, true);
                filesWin.visible = true;
                filesWin.requestActivate();
                return;
            }
            Qt.quit();
        }

        function close(): void {
            Qt.quit();
        }
    }

    FloatingWindow {
        id: filesWin
        title: Strings.t("files.windowTitle", Config.locale)
        implicitWidth: Profile.isTablet ? 1180 : 1120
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

        FilesAppView {
            id: filesView
            anchors.fill: parent
            service: filesSvc
            onCloseRequested: Qt.quit()
        }
    }
}
