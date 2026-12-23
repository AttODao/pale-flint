// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"
import "../core/BarLayoutModel.js" as BarLayoutModel

// Polls user-configured bar.customModules.<name> shell commands via PeriodicCommandPool.
QtObject {
    id: root

    property bool dpmsOff: false

    readonly property var customModules: (Config.bar && Config.bar.customModules && typeof Config.bar.customModules === "object")
        ? Config.bar.customModules
        : ({})
    readonly property var moduleNames: pool.itemNames

    // Reactive map: { [name]: { text, tooltip, ok, icon, clickable } }
    property var outputs: ({})

    function moduleOutput(name) {
        const key = String(name || "");
        if (outputs && Object.prototype.hasOwnProperty.call(outputs, key)) {
            return outputs[key];
        }
        const spec = customModules[key];
        return {
            text: "",
            tooltip: "",
            ok: false,
            icon: (spec && spec.icon) ? String(spec.icon) : "",
            clickable: !!(spec && spec.onClick && String(spec.onClick).trim().length > 0)
        };
    }

    function refreshAll() {
        pool.refreshAll();
    }

    function triggerClick(name) {
        pool.runAction(name);
    }

    property PeriodicCommandPool _pool: PeriodicCommandPool {
        id: pool
        specs: root.customModules
        dpmsOff: root.dpmsOff
        pollCommandKey: "exec"
        actionCommandKey: "onClick"
        defaultIntervalSec: 10
        minIntervalSec: 2
        onCleared: root.outputs = ({})
        onPollFinished: function(name, code, raw) {
            const spec = root.customModules[name];
            if (!spec) return;
            const fmt = (typeof spec.format === "string" && spec.format.length > 0) ? spec.format : "{text}";
            const formatted = BarLayoutModel.formatCustomOutput(raw, fmt, 40);
            const nextOutputs = Object.assign({}, root.outputs);
            nextOutputs[name] = {
                text: formatted,
                tooltip: String(raw || "").trim(),
                ok: code === 0,
                icon: spec.icon ? String(spec.icon) : "",
                clickable: !!(spec.onClick && String(spec.onClick).trim().length > 0)
            };
            root.outputs = nextOutputs;
        }
    }
}
