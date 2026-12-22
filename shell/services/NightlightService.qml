// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../compositor"

// Nightlight color temperature manager using hyprsunset (preferred on Hyprland)
// or wlsunset fallback, respecting Config.nightlight.disableOnHdr (safe for
// attodesk 10-bit HDR cm="hdr" monitors) and logging state transitions once.
QtObject {
    id: root

    readonly property bool enabled: !!(Config.nightlight && Config.nightlight.enabled)
    readonly property int dayTemp: (Config.nightlight && typeof Config.nightlight.dayTemp === "number")
        ? Config.nightlight.dayTemp : 6500
    readonly property int nightTemp: (Config.nightlight && typeof Config.nightlight.nightTemp === "number")
        ? Config.nightlight.nightTemp : 4500
    readonly property bool disableOnHdr: !(Config.nightlight && Config.nightlight.disableOnHdr === false)
    readonly property string backend: (Config.nightlight && Config.nightlight.backend)
        ? String(Config.nightlight.backend) : "auto"

    property bool active: false
    property bool skippedForHdr: false
    property bool hdrDetected: false
    property string _lastLoggedState: ""
    property int _reconcileGen: 0

    Component.onCompleted: _reconcile()

    function toggle() {
        setEnabled(!enabled);
    }

    function setEnabled(val) {
        Config.setStateValue("nightlight.enabled", !!val);
    }

    function _logTransition(stateTag, msg) {
        if (_lastLoggedState === stateTag) return;
        _lastLoggedState = stateTag;
        console.log("[pale-flint][nightlight] " + msg);
    }

    function _reconcile() {
        const gen = ++_reconcileGen;
        if (!enabled) {
            _stopProcess();
            skippedForHdr = false;
            _logTransition("off", "stopped (disabled)");
            return;
        }
        if (disableOnHdr) {
            CompositorAdapter.queryMonitorsJson(function(ok, text) {
                if (gen !== root._reconcileGen) return;
                let hasHdr = false;
                if (ok && text) {
                    try {
                        const mons = JSON.parse(text);
                        if (ListUtil.isListLike(mons)) {
                            for (let i = 0; i < mons.length; i++) {
                                const m = mons[i];
                                if (!m) continue;
                                const cm = String(m.colorManagementPreset || m.cm || "").toLowerCase();
                                if (cm.indexOf("hdr") !== -1 || m.hdr === true) {
                                    hasHdr = true;
                                    break;
                                }
                            }
                        }
                    } catch (e) {
                        hasHdr = false;
                    }
                }
                root.hdrDetected = hasHdr;
                if (hasHdr && root.disableOnHdr) {
                    root._stopProcess();
                    root.skippedForHdr = true;
                    root._logTransition("hdr-skip", "skipped: HDR monitor detected (disableOnHdr=true)");
                } else {
                    root.skippedForHdr = false;
                    root._startProcess(gen);
                }
            });
        } else {
            hdrDetected = false;
            skippedForHdr = false;
            _startProcess(gen);
        }
    }

    function _startProcess(gen) {
        const expectedGen = (gen === undefined) ? _reconcileGen : gen;
        if (sunsetProc.running) {
            sunsetProc.running = false;
        }
        active = false;
        const temp = String(Math.max(1500, Math.min(6500, nightTemp)));
        const day = String(Math.max(1500, Math.min(6500, dayTemp)));
        let probeCmd = "";
        if (backend === "wlsunset") {
            probeCmd = "command -v wlsunset >/dev/null 2>&1 && echo wlsunset";
        } else if (backend === "hyprsunset") {
            probeCmd = "command -v hyprsunset >/dev/null 2>&1 && echo hyprsunset";
        } else {
            probeCmd = "if command -v hyprsunset >/dev/null 2>&1; then echo hyprsunset; elif command -v wlsunset >/dev/null 2>&1; then echo wlsunset; fi";
        }
        probeRunner.coalesce(["sh", "-c", probeCmd], function(code, out) {
            if (expectedGen !== root._reconcileGen || !root.enabled || root.skippedForHdr) return;
            const chosen = String(out || "").trim();
            if (chosen === "hyprsunset") {
                sunsetProc.command = ["hyprsunset", "-t", temp];
            } else if (chosen === "wlsunset") {
                sunsetProc.command = ["wlsunset", "-T", day, "-t", temp];
            } else {
                root.active = false;
                root._logTransition("missing:" + root.backend, "backend unavailable (" + root.backend + ")");
                return;
            }
            sunsetProc.running = true;
            root.active = true;
            root._logTransition("on:" + chosen + ":" + temp, "started " + chosen + " at " + temp + "K");
        });
    }

    function _stopProcess() {
        if (sunsetProc.running) {
            sunsetProc.running = false;
        }
        active = false;
    }

    property Connections _cfgConn: Connections {
        target: Config
        function onConfigFileReloaded() {
            root._reconcile();
        }
        function onStateKeyChanged(key) {
            if (key === "profile" || String(key || "").indexOf("nightlight.") === 0) {
                root._reconcile();
            }
        }
    }

    property CommandRunner _probeRunner: CommandRunner {
        id: probeRunner
    }

    property Process _sunsetProc: Process {
        id: sunsetProc
        onExited: function(code, status) {
            root.active = false;
        }
    }
}
