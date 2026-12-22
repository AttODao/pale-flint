// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/NightlightModel.js" as NightlightModel
import "../compositor"

// Nightlight color temperature manager using hyprsunset (preferred on Hyprland)
// or wlsunset fallback, respecting Config.nightlight.disableOnHdr (safe for
// attodesk 10-bit HDR cm="hdr" monitors), continuous force mode, and local
// day/night scheduling with debounced slider updates.
QtObject {
    id: root

    readonly property bool enabled: !!(Config.nightlight && Config.nightlight.enabled)
    readonly property bool force: !!(Config.nightlight && Config.nightlight.force)
    readonly property int dayTemp: NightlightModel.clampTemp(
        Config.nightlight ? Config.nightlight.dayTemp : undefined,
        NightlightModel.DEFAULT_DAY_TEMP
    )
    readonly property int nightTemp: NightlightModel.clampTemp(
        Config.nightlight ? Config.nightlight.nightTemp : undefined,
        NightlightModel.DEFAULT_NIGHT_TEMP
    )
    readonly property string nightStart: (Config.nightlight && typeof Config.nightlight.nightStart === "string" && Config.nightlight.nightStart.length > 0)
        ? Config.nightlight.nightStart
        : NightlightModel.DEFAULT_NIGHT_START
    readonly property string nightEnd: (Config.nightlight && typeof Config.nightlight.nightEnd === "string" && Config.nightlight.nightEnd.length > 0)
        ? Config.nightlight.nightEnd
        : NightlightModel.DEFAULT_NIGHT_END
    readonly property bool disableOnHdr: !(Config.nightlight && Config.nightlight.disableOnHdr === false)
    readonly property string backend: (Config.nightlight && Config.nightlight.backend)
        ? String(Config.nightlight.backend) : "auto"

    property bool active: false
    property bool skippedForHdr: false
    property bool hdrDetected: false
    property string activeBackend: ""
    property string currentPhase: "off"
    property int effectiveTemp: NightlightModel.DEFAULT_DAY_TEMP
    property string _lastLoggedState: ""
    property string _activeCommandKey: ""
    property bool _scheduleTickNeeded: false
    property int _reconcileGen: 0

    Component.onCompleted: _reconcile()

    Component.onDestruction: {
        reconcileDebounceTimer.stop();
        scheduleTimer.stop();
        _stopProcess();
    }

    function toggle() {
        setEnabled(!enabled);
    }

    function setEnabled(val) {
        Config.setStateValue("nightlight.enabled", !!val);
    }

    function setForce(val) {
        Config.setStateValue("nightlight.force", !!val);
    }

    function setDayTemp(val) {
        Config.setStateValue("nightlight.dayTemp", NightlightModel.snapTemp(val, NightlightModel.DEFAULT_DAY_TEMP));
    }

    function setNightTemp(val) {
        Config.setStateValue("nightlight.nightTemp", NightlightModel.snapTemp(val, NightlightModel.DEFAULT_NIGHT_TEMP));
    }

    function _scheduleConfig() {
        return {
            enabled: root.enabled,
            force: root.force,
            dayTemp: root.dayTemp,
            nightTemp: root.nightTemp,
            nightStart: root.nightStart,
            nightEnd: root.nightEnd
        };
    }

    function _logTransition(stateTag, msg) {
        if (_lastLoggedState === stateTag) return;
        _lastLoggedState = stateTag;
        console.log("[pale-flint][nightlight] " + msg);
    }

    function _scheduleReconcile() {
        reconcileDebounceTimer.restart();
    }

    function _reconcile() {
        const gen = ++_reconcileGen;
        if (!enabled) {
            _stopProcess();
            skippedForHdr = false;
            hdrDetected = false;
            currentPhase = "off";
            effectiveTemp = NightlightModel.DEFAULT_DAY_TEMP;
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
                    root.currentPhase = "off";
                    root.effectiveTemp = NightlightModel.DEFAULT_DAY_TEMP;
                    root._logTransition("hdr-skip", "skipped: HDR monitor detected (disableOnHdr=true)");
                } else {
                    root.skippedForHdr = false;
                    root._probeAndStart(gen);
                }
            });
        } else {
            hdrDetected = false;
            skippedForHdr = false;
            _probeAndStart(gen);
        }
    }

    function _probeAndStart(gen) {
        const expectedGen = (gen === undefined) ? _reconcileGen : gen;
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
            if (chosen !== "hyprsunset" && chosen !== "wlsunset") {
                root._stopProcess();
                root.currentPhase = "off";
                root.effectiveTemp = NightlightModel.DEFAULT_DAY_TEMP;
                root._logTransition("missing:" + root.backend, "backend unavailable (" + root.backend + ")");
                return;
            }
            root._applyResolvedForBackend(chosen, expectedGen);
        });
    }

    function _applyResolvedForBackend(chosen, expectedGen) {
        if (expectedGen !== undefined && expectedGen !== root._reconcileGen) return;
        if (!root.enabled || root.skippedForHdr) {
            root._stopProcess();
            return;
        }
        const cfg = root._scheduleConfig();
        const resolved = NightlightModel.resolveSchedule(cfg, new Date());
        const cmd = NightlightModel.buildBackendCommand(chosen, resolved, cfg);
        root.currentPhase = resolved.phase;
        root.effectiveTemp = resolved.targetTemp;
        root._scheduleTickNeeded = NightlightModel.needsPeriodicScheduleTick(chosen, resolved, cfg);
        if (cmd.length === 0) {
            root._stopProcess();
            root._logTransition("missing:" + chosen, "backend command empty (" + chosen + ")");
            return;
        }
        const cmdKey = cmd.join("\u0000");
        const modeTag = resolved.force ? "forced" : resolved.phase;
        if (sunsetProc.running && root._activeCommandKey === cmdKey) {
            root.active = true;
            root.activeBackend = chosen;
            root._logTransition(
                "on:" + chosen + ":" + modeTag + ":" + cmd.join(" "),
                "active " + chosen + " (" + modeTag + ", " + resolved.targetTemp + "K)"
            );
            return;
        }
        root._activeCommandKey = cmdKey;
        root.activeBackend = chosen;
        if (sunsetProc.running) {
            sunsetProc.running = false;
        }
        sunsetProc.command = cmd;
        sunsetProc.running = true;
        root.active = true;
        root._logTransition(
            "on:" + chosen + ":" + modeTag + ":" + cmd.join(" "),
            "started " + chosen + " (" + modeTag + ", " + resolved.targetTemp + "K)"
        );
    }

    function _stopProcess() {
        _scheduleTickNeeded = false;
        _activeCommandKey = "";
        activeBackend = "";
        if (sunsetProc.running) {
            sunsetProc.running = false;
        }
        active = false;
    }

    property Timer _reconcileDebounceTimer: Timer {
        id: reconcileDebounceTimer
        interval: 120
        repeat: false
        onTriggered: root._reconcile()
    }

    property Timer _scheduleTimer: Timer {
        id: scheduleTimer
        interval: 60000
        repeat: true
        running: root._scheduleTickNeeded && root.enabled && !root.skippedForHdr && root.active
        onTriggered: {
            if (root.activeBackend.length > 0) {
                root._applyResolvedForBackend(root.activeBackend, root._reconcileGen);
            } else {
                root._reconcile();
            }
        }
    }

    property Connections _cfgConn: Connections {
        target: Config
        function onConfigFileReloaded() {
            root._scheduleReconcile();
        }
        function onStateKeyChanged(key) {
            if (key === "profile" || String(key || "").indexOf("nightlight.") === 0) {
                root._scheduleReconcile();
            }
        }
    }

    property CommandRunner _probeRunner: CommandRunner {
        id: probeRunner
    }

    property Process _sunsetProc: Process {
        id: sunsetProc
        onExited: function(code, status) {
            if (sunsetProc.running) return;
            root.active = false;
            root._activeCommandKey = "";
            if (!root.enabled || root.skippedForHdr) {
                root._scheduleTickNeeded = false;
                root.activeBackend = "";
                root.currentPhase = "off";
            }
        }
    }
}
