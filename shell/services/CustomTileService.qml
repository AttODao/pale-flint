// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"

// Polls user-configured quickSettings.customTiles.<name> status commands via PeriodicCommandPool.
QtObject {
    id: root

    property bool dpmsOff: false

    readonly property var customTiles: (Config.quickSettings && Config.quickSettings.customTiles && typeof Config.quickSettings.customTiles === "object")
        ? Config.quickSettings.customTiles
        : ({})
    readonly property var tileNames: pool.itemNames

    // Reactive map: { [name]: { active: bool, subtitle: string, busy: bool } }
    property var states: ({})

    function tileState(name) {
        const key = String(name || "");
        if (states && Object.prototype.hasOwnProperty.call(states, key)) {
            return states[key];
        }
        return {
            active: false,
            subtitle: "Off",
            busy: false
        };
    }

    function tileSpec(name) {
        const key = String(name || "");
        return (customTiles && customTiles[key]) ? customTiles[key] : null;
    }

    function refreshAll() {
        pool.refreshAll();
    }

    function toggleTile(name) {
        pool.runAction(name);
    }

    property PeriodicCommandPool _pool: PeriodicCommandPool {
        id: pool
        specs: root.customTiles
        dpmsOff: root.dpmsOff
        pollCommandKey: "execStatus"
        actionCommandKey: "execToggle"
        defaultIntervalSec: 15
        minIntervalSec: 2
        onCleared: root.states = ({})
        onPollFinished: function(name, code, raw) {
            if (!root.customTiles[name]) return;
            const isActive = code === 0;
            const firstLine = String(raw || "").split(/\r?\n/)[0].trim();
            const nextStates = Object.assign({}, root.states);
            nextStates[name] = {
                active: isActive,
                subtitle: firstLine.length > 0 ? firstLine : (isActive ? "On" : "Off"),
                busy: false
            };
            root.states = nextStates;
        }
        onActionStarted: function(name) {
            const prev = root.tileState(name);
            const nextStates = Object.assign({}, root.states);
            nextStates[name] = {
                active: prev.active,
                subtitle: prev.subtitle,
                busy: true
            };
            root.states = nextStates;
        }
    }
}
