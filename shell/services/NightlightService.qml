import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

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
        if (!enabled) {
            _stopProcess();
            skippedForHdr = false;
            _logTransition("off", "stopped (disabled)");
            return;
        }
        if (disableOnHdr) {
            hdrCheckProc.running = true;
        } else {
            hdrDetected = false;
            skippedForHdr = false;
            _startProcess();
        }
    }

    function _startProcess() {
        if (sunsetProc.running) {
            sunsetProc.running = false;
        }
        const temp = String(Math.max(1500, Math.min(6500, nightTemp)));
        const day = String(Math.max(1500, Math.min(6500, dayTemp)));
        if (backend === "wlsunset") {
            sunsetProc.command = ["wlsunset", "-T", day, "-t", temp];
        } else {
            // hyprsunset preferred on Hyprland, falling back to wlsunset if unavailable
            sunsetProc.command = [
                "sh", "-c",
                "if command -v hyprsunset >/dev/null 2>&1; then exec hyprsunset -t \"$1\"; elif command -v wlsunset >/dev/null 2>&1; then exec wlsunset -T \"$2\" -t \"$1\"; fi",
                "sh", temp, day
            ];
        }
        sunsetProc.running = true;
        active = true;
        _logTransition("on:" + temp, "started at " + temp + "K");
    }

    function _stopProcess() {
        if (sunsetProc.running) {
            sunsetProc.running = false;
        }
        active = false;
    }

    property Connections _cfgConn: Connections {
        target: Config
        function onReloaded() {
            root._reconcile();
        }
    }

    property Process _hdrCheckProc: Process {
        id: hdrCheckProc
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let hasHdr = false;
                try {
                    const mons = JSON.parse(text);
                    if (Array.isArray(mons)) {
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
                root.hdrDetected = hasHdr;
                if (hasHdr && root.disableOnHdr) {
                    root._stopProcess();
                    root.skippedForHdr = true;
                    root._logTransition("hdr-skip", "skipped: HDR monitor detected (disableOnHdr=true)");
                } else {
                    root.skippedForHdr = false;
                    root._startProcess();
                }
            }
        }
    }

    property Process _sunsetProc: Process {
        id: sunsetProc
        onExited: function(code, status) {
            root.active = false;
        }
    }
}
