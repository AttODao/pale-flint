import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../compositor"
import "../core/BackgroundAudioModel.js" as BackgroundAudioModel

// Mutes PipeWire Stream/Output/Audio streams belonging to hidden or non-visible
// apps on the tablet profile (zero python3/jq dependency; uses pw-dump, pw-mon,
// wpctl, and pure POSIX sh + QML JS).
Scope {
    id: root

    property bool isHomeVisible: false
    property bool locked: false
    property bool recentsActive: false
    property bool dpmsOff: false
    property var tabletWindowService: null
    property var droidloomService: null
    property var appRegistry: null

    readonly property bool enabled: Profile.isTablet
        && (!Config.tablet || Config.tablet.muteHiddenApps !== false)

    property var managedMutedIds: ({})
    // Optional test seam to capture mute/unmute actions without spawning wpctl.
    property var _commandHandler: null
    property var _pendingActions: []
    property bool _syncPending: false

    function _collectAndroidAppIds() {
        const ids = {};
        if (root.droidloomService && ListUtil.isListLike(root.droidloomService.androidApps)) {
            const dlApps = root.droidloomService.androidApps;
            for (let i = 0; i < dlApps.length; i++) {
                const a = dlApps[i];
                if (!a) continue;
                if (a.id) ids[String(a.id).toLowerCase()] = true;
                if (a.startupWMClass) ids[String(a.startupWMClass).toLowerCase()] = true;
            }
        }
        if (root.appRegistry && ListUtil.isListLike(root.appRegistry.apps)) {
            const regApps = root.appRegistry.apps;
            for (let j = 0; j < regApps.length; j++) {
                const r = regApps[j];
                if (!r || !r.isAndroid) continue;
                if (r.id) ids[String(r.id).toLowerCase()] = true;
                if (r.startupWMClass) ids[String(r.startupWMClass).toLowerCase()] = true;
            }
        }
        return ids;
    }

    function scheduleSync(delayMs) {
        if (!root.enabled) return;
        const ms = (typeof delayMs === "number" && delayMs >= 0) ? delayMs : 80;
        if (ms <= 0) {
            syncDebounceTimer.stop();
            probe();
            return;
        }
        syncDebounceTimer.interval = ms;
        syncDebounceTimer.restart();
    }

    function probe() {
        if (!root.enabled) return;
        if (probeProc.running) {
            root._syncPending = true;
            return;
        }
        root._syncPending = false;
        const script =
            "set -f\n" +
            "command -v pw-dump >/dev/null 2>&1 || exit 0\n" +
            "dl_pid=0\n" +
            "for f in /proc/[0-9]*/stat; do\n" +
            "  [ -r \"$f\" ] || continue\n" +
            "  p=\"${f#/proc/}\"\n" +
            "  p=\"${p%/stat}\"\n" +
            "  [ \"$p\" = \"$$\" ] && continue\n" +
            "  IFS= read -r line < \"$f\" 2>/dev/null || continue\n" +
            "  case \"$line\" in\n" +
            "    *\"(droidloom-wayla)\"*) dl_pid=\"$p\" ;;\n" +
            "  esac\n" +
            "  rest=\"${line##*) }\"\n" +
            "  set -- $rest\n" +
            "  if [ -n \"$2\" ]; then\n" +
            "    printf 'PPID:%s %s\\n' \"$p\" \"$2\"\n" +
            "  fi\n" +
            "done\n" +
            "if [ \"$dl_pid\" = \"0\" ]; then\n" +
            "  for c in /proc/[0-9]*/cmdline; do\n" +
            "    [ -r \"$c\" ] || continue\n" +
            "    p=\"${c#/proc/}\"\n" +
            "    p=\"${p%/cmdline}\"\n" +
            "    [ \"$p\" = \"$$\" ] && continue\n" +
            "    arg0=$(tr '\\0' '\\n' < \"$c\" 2>/dev/null | sed -n '1p')\n" +
            "    case \"$arg0\" in\n" +
            "      droidloom-wayland|*/droidloom-wayland) dl_pid=\"$p\"; break ;;\n" +
            "    esac\n" +
            "  done\n" +
            "fi\n" +
            "printf 'DROIDLOOM_PID:%s\\n' \"$dl_pid\"\n" +
            "printf 'PW_DUMP_BEGIN\\n'\n" +
            "pw-dump 2>/dev/null || printf '[]\\n'\n";
        probeProc.command = ["sh", "-c", script];
        probeProc.running = true;
    }

    function _handleProbeOutput(raw) {
        if (!root.enabled) return;
        const text = String(raw || "");
        const marker = "PW_DUMP_BEGIN";
        const idx = text.indexOf(marker);
        if (idx < 0) return;

        const header = text.slice(0, idx);
        const dumpText = text.slice(idx + marker.length).trim();

        const ppidLines = [];
        let droidloomWaylandPid = 0;
        const hLines = header.split(/\r?\n/);
        for (let i = 0; i < hLines.length; i++) {
            const line = hLines[i].trim();
            if (line.indexOf("PPID:") === 0) {
                ppidLines.push(line.slice(5));
            } else if (line.indexOf("DROIDLOOM_PID:") === 0) {
                const n = Number(line.slice(14));
                if (isFinite(n) && n > 0) droidloomWaylandPid = Math.round(n);
            }
        }

        const streams = BackgroundAudioModel.parsePwDump(dumpText);
        const ppidMap = BackgroundAudioModel.parsePpidTable(ppidLines.join("\n"));
        const activeWsId = (CompositorAdapter.activeWorkspace && typeof CompositorAdapter.activeWorkspace.id === "number")
            ? CompositorAdapter.activeWorkspace.id
            : -1;
        const stashedMap = (root.tabletWindowService && typeof root.tabletWindowService.stashedAddressMap === "function")
            ? root.tabletWindowService.stashedAddressMap()
            : ({});

        const res = BackgroundAudioModel.evaluateStreams(streams, {
            isHomeVisible: root.isHomeVisible,
            locked: root.locked,
            recentsActive: root.recentsActive,
            dpmsOff: root.dpmsOff,
            activeWorkspaceId: activeWsId,
            toplevels: CompositorAdapter.toplevels,
            stashedAddresses: stashedMap,
            ppidMap: ppidMap,
            droidloomWaylandPid: droidloomWaylandPid,
            shellPid: Quickshell.processId,
            androidAppIds: root._collectAndroidAppIds(),
            managedMutedIds: root.managedMutedIds
        });

        root.managedMutedIds = res.managedMutedIds;
        root._applyActions(res.actions);
    }

    function _applyActions(actions) {
        if (!ListUtil.isListLike(actions) || actions.length === 0) return;
        if (typeof root._commandHandler === "function") {
            root._commandHandler(actions);
            return;
        }
        if (applyProc.running) {
            const queued = ListUtil.isListLike(root._pendingActions) ? ListUtil.toArray(root._pendingActions) : [];
            for (let i = 0; i < actions.length; i++) {
                queued.push(actions[i]);
            }
            root._pendingActions = queued;
            return;
        }
        const argv = [
            "sh", "-c",
            "command -v wpctl >/dev/null 2>&1 || exit 0; " +
            "while [ \"$#\" -ge 2 ]; do wpctl set-mute \"$1\" \"$2\" >/dev/null 2>&1 || true; shift 2; done",
            "sh"
        ];
        for (let j = 0; j < actions.length; j++) {
            const act = actions[j];
            if (!act || !act.id) continue;
            argv.push(String(act.id));
            argv.push(act.mute ? "1" : "0");
        }
        if (argv.length <= 4) return;
        applyProc.command = argv;
        applyProc.running = true;
    }

    function _unmuteAllManaged() {
        const actions = BackgroundAudioModel.buildUnmuteAllActions(root.managedMutedIds);
        root.managedMutedIds = ({});
        if (actions.length > 0) {
            root._applyActions(actions);
        }
    }

    onEnabledChanged: {
        if (enabled) {
            root.scheduleSync(80);
        } else {
            syncDebounceTimer.stop();
            pwMonDebounceTimer.stop();
            pwMonRestartTimer.stop();
            root._syncPending = false;
            root._unmuteAllManaged();
        }
    }

    onIsHomeVisibleChanged: root.scheduleSync(80)
    onLockedChanged: root.scheduleSync(80)
    onRecentsActiveChanged: root.scheduleSync(80)
    onDpmsOffChanged: root.scheduleSync(80)

    Component.onCompleted: {
        if (root.enabled) {
            root.scheduleSync(80);
        }
    }

    Component.onDestruction: {
        syncDebounceTimer.stop();
        pwMonDebounceTimer.stop();
        pwMonRestartTimer.stop();
        root._unmuteAllManaged();
    }

    Connections {
        target: CompositorAdapter
        function onActiveWorkspaceChanged() {
            root.scheduleSync(80);
        }
        function onToplevelsChanged() {
            root.scheduleSync(80);
        }
        function onActiveToplevelChanged() {
            root.scheduleSync(80);
        }
    }

    Connections {
        target: root.tabletWindowService
        ignoreUnknownSignals: true
        function onStashChanged() {
            root.scheduleSync(80);
        }
    }

    Timer {
        id: syncDebounceTimer
        interval: 80
        repeat: false
        onTriggered: root.probe()
    }

    Timer {
        id: pwMonDebounceTimer
        interval: 150
        repeat: false
        onTriggered: root.probe()
    }

    Timer {
        id: pwMonRestartTimer
        interval: 5000
        repeat: false
        onTriggered: {
            if (root.enabled && !pwMonProc.running) {
                pwMonProc.running = true;
            }
        }
    }

    Process {
        id: pwMonProc
        running: root.enabled
        command: [
            "sh", "-c",
            "command -v pw-mon >/dev/null 2>&1 && exec pw-mon -N 2>/dev/null || exit 0"
        ]
        stdout: SplitParser {
            onRead: function(line) {
                if (!root.enabled) return;
                const s = String(line || "");
                if (s.indexOf("added:") >= 0
                        || s.indexOf("changed:") >= 0
                        || s.indexOf("removed:") >= 0
                        || s.indexOf("Stream/Output/Audio") >= 0) {
                    pwMonDebounceTimer.restart();
                }
            }
        }
        onExited: function(exitCode) {
            if (root.enabled && exitCode !== 0) {
                pwMonRestartTimer.restart();
            }
        }
    }

    Process {
        id: probeProc
        stdout: StdioCollector {
            onStreamFinished: root._handleProbeOutput(text)
        }
        onExited: function() {
            if (root._syncPending && root.enabled) {
                root._syncPending = false;
                syncDebounceTimer.restart();
            }
        }
    }

    Process {
        id: applyProc
        onExited: function() {
            if (ListUtil.isListLike(root._pendingActions) && root._pendingActions.length > 0) {
                const next = root._pendingActions.slice();
                root._pendingActions = [];
                root._applyActions(next);
            }
        }
    }
}
