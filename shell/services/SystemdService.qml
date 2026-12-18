import QtQuick
import Quickshell
import Quickshell.Io
import "../core/AppSearch.js" as AppSearch

// Systemd user & system unit listing and control (start / stop / restart).
// System units rely on systemd's native Polkit authorization.
Scope {
    id: root

    property var userUnits: []
    property var systemUnits: []
    property bool loading: false

    readonly property var units: {
        const merged = [];
        if (Array.isArray(userUnits)) {
            for (let i = 0; i < userUnits.length; i++) merged.push(userUnits[i]);
        }
        if (Array.isArray(systemUnits)) {
            for (let j = 0; j < systemUnits.length; j++) merged.push(systemUnits[j]);
        }
        return merged;
    }

    signal actionFinished(string unitName, string action, bool ok)

    function search(query, limit) {
        return AppSearch.searchUnits(units, query, limit || 40);
    }

    function refresh() {
        loading = true;
        if (!userListProc.running) {
            userListProc.running = true;
        }
        if (!systemListProc.running) {
            systemListProc.running = true;
        }
    }

    function _parseUnitsJson(rawText, scopeName) {
        const text = String(rawText || "").trim();
        if (!text) return [];
        try {
            const parsed = JSON.parse(text);
            if (!Array.isArray(parsed)) return [];
            const out = [];
            for (let i = 0; i < parsed.length; i++) {
                const u = parsed[i];
                if (!u || !u.unit) continue;
                out.push({
                    name: String(u.unit),
                    description: String(u.description || ""),
                    loadState: String(u.load || ""),
                    activeState: String(u.active || ""),
                    subState: String(u.sub || ""),
                    scope: scopeName
                });
            }
            return out;
        } catch (e) {
            return [];
        }
    }

    function runAction(unitName, scopeName, action) {
        const name = String(unitName || "").trim();
        if (!name) return false;
        if (action !== "start" && action !== "stop" && action !== "restart") return false;
        const argv = (scopeName === "user")
            ? ["systemctl", "--user", action, name]
            : ["systemctl", action, name];
        actionProc.pendingUnit = name;
        actionProc.pendingAction = action;
        actionProc.command = argv;
        actionProc.running = true;
        return true;
    }

    Process {
        id: userListProc
        command: ["systemctl", "--user", "list-units", "--type=service,timer,socket", "--all", "--no-pager", "--output=json"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.userUnits = root._parseUnitsJson(this.text, "user");
                if (!systemListProc.running) root.loading = false;
            }
        }
        onExited: function() {
            if (!systemListProc.running) root.loading = false;
        }
    }

    Process {
        id: systemListProc
        command: ["systemctl", "list-units", "--type=service,timer,socket", "--all", "--no-pager", "--output=json"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.systemUnits = root._parseUnitsJson(this.text, "system");
                if (!userListProc.running) root.loading = false;
            }
        }
        onExited: function() {
            if (!userListProc.running) root.loading = false;
        }
    }

    Process {
        id: actionProc
        property string pendingUnit: ""
        property string pendingAction: ""
        onExited: function(exitCode) {
            root.actionFinished(pendingUnit, pendingAction, exitCode === 0);
            root.refresh();
        }
    }
}
