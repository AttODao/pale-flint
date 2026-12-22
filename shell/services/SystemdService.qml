// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import "../core"
import "../core/ListUtil.js" as ListUtil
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
        const uList = ListUtil.toArray(userUnits);
        for (let i = 0; i < uList.length; i++) merged.push(uList[i]);
        const sList = ListUtil.toArray(systemUnits);
        for (let j = 0; j < sList.length; j++) merged.push(sList[j]);
        return merged;
    }

    signal actionFinished(string unitName, string action, bool ok)

    function search(query, limit) {
        return AppSearch.searchUnits(units, query, limit || 40);
    }

    function refresh() {
        loading = true;
        userListRunner.coalesce(
            ["systemctl", "--user", "list-units", "--type=service,timer,socket", "--all", "--no-pager", "--output=json"],
            function(code, out) {
                root.userUnits = root._parseUnitsJson(out, "user");
                if (!systemListRunner.busy) root.loading = false;
            }
        );
        systemListRunner.coalesce(
            ["systemctl", "list-units", "--type=service,timer,socket", "--all", "--no-pager", "--output=json"],
            function(code, out) {
                root.systemUnits = root._parseUnitsJson(out, "system");
                if (!userListRunner.busy) root.loading = false;
            }
        );
    }

    function _parseUnitsJson(rawText, scopeName) {
        const text = String(rawText || "").trim();
        if (!text) return [];
        try {
            const parsed = JSON.parse(text);
            if (!ListUtil.isListLike(parsed)) return [];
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
        actionRunner.enqueue(argv, function(exitCode) {
            root.actionFinished(name, action, exitCode === 0);
            root.refresh();
        });
        return true;
    }

    CommandRunner {
        id: userListRunner
    }

    CommandRunner {
        id: systemListRunner
    }

    CommandRunner {
        id: actionRunner
    }
}
