import QtQuick
import Quickshell
import Quickshell.Io
import "core"
import "compositor"
import "components"

ShellRoot {
    id: root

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

    IpcRouter {
        id: ipcRouter
        onOskActionRequested: function(action) {
            CompositorAdapter.oskCommand(action);
        }
        onMonitorsActionRequested: function(action) {
            if (action === "on") CompositorAdapter.setMonitorPower("", true);
            else if (action === "off") CompositorAdapter.setMonitorPower("", false);
        }
    }

    // Minimal Wave 1 foundation bar so headless compositor capture verifies a rendered surface.
    PanelWindow {
        id: foundationBar
        anchors {
            top: true
            left: true
            right: true
        }
        implicitHeight: Profile.isTablet ? 36 : 32
        exclusiveZone: implicitHeight
        color: "transparent"

        Surface {
            anchors.fill: parent
            radius: 0
            elevation: "panel"

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Rectangle {
                    width: 8
                    height: 8
                    radius: 4
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.accent
                }

                Text {
                    text: "pale-flint"
                    color: Theme.inkHi
                    font.family: Theme.fontSans
                    font.pixelSize: 13
                    font.weight: Font.Medium
                }
            }

            Text {
                anchors.centerIn: parent
                text: Profile.activeProfile + " · " + Theme.mode
                color: Theme.inkMuted
                font.family: Theme.fontMono
                font.pixelSize: 12
            }
        }
    }
}
