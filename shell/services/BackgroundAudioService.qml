// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../compositor"
import "../core/BackgroundAudioModel.js" as BackgroundAudioModel

// Mutes PipeWire Stream/Output/Audio streams belonging to hidden or non-visible
// apps on the tablet profile using in-process Quickshell.Services.Pipewire
// bindings (zero pw-mon/pw-dump/wpctl subprocesses). Performs lazy on-demand
// /proc PPID ancestry lookups only when !allAppsHidden and a non-excluded
// stream has an unmapped PID.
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
    readonly property bool allAppsHidden: !!(root.isHomeVisible || root.locked || root.recentsActive || root.dpmsOff)

    readonly property var _allNodes: (Pipewire.nodes && Pipewire.nodes.values) ? Pipewire.nodes.values : []
    readonly property var streamNodes: {
        const out = [];
        const vals = root._allNodes;
        if (!ListUtil.isListLike(vals)) return out;
        for (let i = 0; i < vals.length; i++) {
            const node = vals[i];
            if (node && node.isStream) {
                out.push(node);
            }
        }
        return out;
    }

    property var managedMutedIds: ({})
    property var _observedVisibleIds: ({})
    property var _managedNodesById: ({})
    property var _ppidCache: ({})
    property int _droidloomPid: 0
    property bool _droidloomChecked: false
    property bool _ppidLookupQueued: false
    // Optional test seam to observe or intercept lazy /proc lookups without spawning sh.
    property var _ppidLookupHandler: null

    // Keep stream node properties and .audio.muted live-bound in-process.
    PwObjectTracker {
        objects: root.streamNodes
    }

    Instantiator {
        model: root.enabled ? root.streamNodes : []
        delegate: QtObject {
            id: streamWatcher
            required property var modelData

            property Connections nodeConns: Connections {
                target: streamWatcher.modelData || null
                ignoreUnknownSignals: true
                function onPropertiesChanged() {
                    root.scheduleSync(40);
                }
                function onReadyChanged() {
                    root.scheduleSync(40);
                }
                function onAudioChanged() {
                    root.scheduleSync(40);
                }
            }

            property Connections audioConns: Connections {
                target: (streamWatcher.modelData && streamWatcher.modelData.audio)
                    ? streamWatcher.modelData.audio
                    : null
                ignoreUnknownSignals: true
                function onMutedChanged() {
                    root.scheduleSync(40);
                }
            }
        }
    }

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

    function _buildStreamNodeMap(nodes) {
        const map = {};
        if (!ListUtil.isListLike(nodes)) return map;
        for (let i = 0; i < nodes.length; i++) {
            const node = nodes[i];
            if (!node) continue;
            const n = Number(node.id);
            if (isFinite(n) && n > 0) {
                map[String(Math.round(n))] = node;
            }
        }
        return map;
    }

    function scheduleSync(delayMs) {
        if (!root.enabled) return;
        const ms = (typeof delayMs === "number" && delayMs >= 0) ? delayMs : 80;
        if (ms <= 0) {
            syncDebounceTimer.stop();
            sync();
            return;
        }
        syncDebounceTimer.interval = ms;
        syncDebounceTimer.restart();
    }

    function _requestPpidLookup(pids, findDroidloom) {
        if (root.allAppsHidden || !root.enabled) return;
        const targetPids = ListUtil.isListLike(pids) ? ListUtil.toArray(pids) : [];
        if (targetPids.length === 0 && !findDroidloom) return;

        if (typeof root._ppidLookupHandler === "function") {
            const resultText = root._ppidLookupHandler(targetPids, !!findDroidloom);
            if (typeof resultText === "string" && resultText.length > 0) {
                root._mergePpidOutput(resultText, targetPids, !!findDroidloom);
            }
            return;
        }

        if (ppidProc.running) {
            root._ppidLookupQueued = true;
            return;
        }
        root._ppidLookupQueued = false;

        const script =
            "set -f\n" +
            "walk_chain() {\n" +
            "  cur=\"$1\"\n" +
            "  depth=0\n" +
            "  while [ \"$depth\" -lt 32 ]; do\n" +
            "    case \"$cur\" in\n" +
            "      ''|*[!0-9]*|0|1) break ;;\n" +
            "    esac\n" +
            "    f=\"/proc/$cur/stat\"\n" +
            "    if [ ! -r \"$f\" ]; then\n" +
            "      printf 'PPID:%s 0\\n' \"$cur\"\n" +
            "      break\n" +
            "    fi\n" +
            "    IFS= read -r line < \"$f\" 2>/dev/null || {\n" +
            "      printf 'PPID:%s 0\\n' \"$cur\"\n" +
            "      break\n" +
            "    }\n" +
            "    rest=\"${line##*) }\"\n" +
            "    set -- $rest\n" +
            "    pp=\"$2\"\n" +
            "    case \"$pp\" in\n" +
            "      ''|*[!0-9]*) pp=0 ;;\n" +
            "    esac\n" +
            "    printf 'PPID:%s %s\\n' \"$cur\" \"$pp\"\n" +
            "    [ \"$pp\" -le 1 ] || [ \"$pp\" = \"$cur\" ] && break\n" +
            "    cur=\"$pp\"\n" +
            "    depth=$((depth + 1))\n" +
            "  done\n" +
            "}\n" +
            "if [ \"${1:-}\" = \"--find-dl\" ]; then\n" +
            "  shift\n" +
            "  dl_pid=0\n" +
            "  for f in /proc/[0-9]*/stat; do\n" +
            "    [ -r \"$f\" ] || continue\n" +
            "    p=\"${f#/proc/}\"\n" +
            "    p=\"${p%/stat}\"\n" +
            "    IFS= read -r line < \"$f\" 2>/dev/null || continue\n" +
            "    case \"$line\" in\n" +
            "      *\"(droidloom-wayla)\"*) dl_pid=\"$p\"; break ;;\n" +
            "    esac\n" +
            "  done\n" +
            "  if [ \"$dl_pid\" = \"0\" ]; then\n" +
            "    for c in /proc/[0-9]*/cmdline; do\n" +
            "      [ -r \"$c\" ] || continue\n" +
            "      p=\"${c#/proc/}\"\n" +
            "      p=\"${p%/cmdline}\"\n" +
            "      arg0=$(tr '\\0' '\\n' < \"$c\" 2>/dev/null | sed -n '1p')\n" +
            "      case \"$arg0\" in\n" +
            "        droidloom-wayland|*/droidloom-wayland) dl_pid=\"$p\"; break ;;\n" +
            "      esac\n" +
            "    done\n" +
            "  fi\n" +
            "  printf 'DROIDLOOM_PID:%s\\n' \"$dl_pid\"\n" +
            "fi\n" +
            "for pid in \"$@\"; do\n" +
            "  walk_chain \"$pid\"\n" +
            "done\n";

        const argv = ["sh", "-c", script, "sh"];
        if (findDroidloom) {
            argv.push("--find-dl");
        }
        for (let i = 0; i < targetPids.length; i++) {
            argv.push(String(targetPids[i]));
        }
        ppidProc._requestedPids = targetPids;
        ppidProc._requestedDl = !!findDroidloom;
        ppidProc._merged = false;
        ppidProc.command = argv;
        ppidProc.running = true;
    }

    function _mergePpidOutput(raw, requestedPids, requestedDl) {
        const nextCache = Object.assign({}, root._ppidCache || {});
        const ppidLines = [];
        const lines = String(raw || "").split(/\r?\n/);
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            if (line.indexOf("PPID:") === 0) {
                ppidLines.push(line.slice(5));
            } else if (line.indexOf("DROIDLOOM_PID:") === 0) {
                const n = Number(line.slice(14));
                root._droidloomPid = (isFinite(n) && n > 0) ? Math.round(n) : 0;
                root._droidloomChecked = true;
            }
        }
        if (requestedDl) {
            root._droidloomChecked = true;
        }
        const parsed = BackgroundAudioModel.parsePpidTable(ppidLines.join("\n"));
        const pKeys = Object.keys(parsed);
        for (let j = 0; j < pKeys.length; j++) {
            nextCache[pKeys[j]] = parsed[pKeys[j]];
        }
        const req = ListUtil.isListLike(requestedPids) ? ListUtil.toArray(requestedPids) : [];
        for (let k = 0; k < req.length; k++) {
            const key = String(req[k]);
            if (!Object.prototype.hasOwnProperty.call(nextCache, key)) {
                nextCache[key] = 0;
            }
        }
        root._ppidCache = nextCache;
    }

    function _applyActions(actions, nodeMap) {
        if (!ListUtil.isListLike(actions) || actions.length === 0) return;
        const nodes = nodeMap || {};
        const managedNodes = Object.assign({}, root._managedNodesById || {});
        for (let i = 0; i < actions.length; i++) {
            const act = actions[i];
            if (!act || !act.id) continue;
            const idKey = String(act.id);
            const node = nodes[idKey] || managedNodes[idKey] || null;
            if (node && node.audio) {
                const targetMuted = !!act.mute;
                if (!!node.audio.muted !== targetMuted) {
                    node.audio.muted = targetMuted;
                }
            }
            if (act.mute && node) {
                managedNodes[idKey] = node;
            } else if (!act.mute) {
                delete managedNodes[idKey];
            }
        }
        root._managedNodesById = managedNodes;
    }

    function _pruneManagedNodes(nextManaged, nodeMap) {
        const nextNodes = {};
        const keys = Object.keys(nextManaged || {});
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            if (!nextManaged[k]) continue;
            const node = (nodeMap && nodeMap[k]) || (root._managedNodesById && root._managedNodesById[k]) || null;
            if (node) {
                nextNodes[k] = node;
            }
        }
        root._managedNodesById = nextNodes;
    }

    function _unmuteAllManaged() {
        const actions = BackgroundAudioModel.buildUnmuteAllActions(root.managedMutedIds);
        const nodeMap = root._buildStreamNodeMap(root.streamNodes);
        if (actions.length > 0) {
            root._applyActions(actions, nodeMap);
        }
        root.managedMutedIds = ({});
        root._managedNodesById = ({});
    }

    function sync() {
        if (!root.enabled) return;

        const streamNodes = root.streamNodes;
        const nodeMap = root._buildStreamNodeMap(streamNodes);
        const streams = BackgroundAudioModel.extractStreamsFromNodes(streamNodes);

        // Evict stale PPID cache entries for disappeared streams.
        root._ppidCache = BackgroundAudioModel.prunePpidCache(root._ppidCache, streams);

        let hasDroidloomStream = false;
        for (let i = 0; i < streams.length; i++) {
            if (BackgroundAudioModel.isAndroidStream(streams[i])) {
                hasDroidloomStream = true;
                break;
            }
        }
        if (!hasDroidloomStream) {
            root._droidloomPid = 0;
            root._droidloomChecked = false;
        }

        // Only perform lazy /proc ancestry lookups when !allAppsHidden AND
        // a non-excluded stream has an unmapped PID (or droidloom PID is unknown).
        const unmappedSet = {};
        if (!root.allAppsHidden) {
            const unmappedPids = BackgroundAudioModel.findUnmappedStreamPids(streams, root._ppidCache);
            const needDl = hasDroidloomStream && !root._droidloomChecked;
            if (unmappedPids.length > 0 || needDl) {
                for (let u = 0; u < unmappedPids.length; u++) {
                    unmappedSet[String(unmappedPids[u])] = true;
                }
                root._requestPpidLookup(unmappedPids, needDl);
            }
        }

        // Re-check unmapped streams after synchronous test handler updates (if any).
        const pendingPids = root.allAppsHidden
            ? []
            : BackgroundAudioModel.findUnmappedStreamPids(streams, root._ppidCache);
        const deferMap = {};
        for (let d = 0; d < pendingPids.length; d++) {
            deferMap[String(pendingPids[d])] = true;
        }
        const evalStreams = pendingPids.length === 0
            ? streams
            : streams.filter(function(s) {
                return s && (BackgroundAudioModel.isAndroidStream(s) || !deferMap[String(s.pid)]);
            });

        const activeWsId = (CompositorAdapter.activeWorkspace && typeof CompositorAdapter.activeWorkspace.id === "number")
            ? CompositorAdapter.activeWorkspace.id
            : -1;
        const stashedMap = (root.tabletWindowService && typeof root.tabletWindowService.stashedAddressMap === "function")
            ? root.tabletWindowService.stashedAddressMap()
            : ({});

        const res = BackgroundAudioModel.evaluateStreams(evalStreams, {
            isHomeVisible: root.isHomeVisible,
            locked: root.locked,
            recentsActive: root.recentsActive,
            dpmsOff: root.dpmsOff,
            activeWorkspaceId: activeWsId,
            toplevels: CompositorAdapter.toplevels,
            stashedAddresses: stashedMap,
            ppidMap: root._ppidCache,
            droidloomWaylandPid: root._droidloomPid,
            shellPid: Quickshell.processId,
            androidAppIds: root._collectAndroidAppIds(),
            managedMutedIds: root.managedMutedIds,
            observedVisibleIds: root._observedVisibleIds
        });

        // Preserve managed-muted tracking for any deferred streams until their PPID resolves.
        const nextManaged = Object.assign({}, res.managedMutedIds || {});
        const nextObservedVisible = Object.assign({}, res.observedVisibleIds || {});
        if (pendingPids.length > 0 && root.managedMutedIds) {
            for (let sIdx = 0; sIdx < streams.length; sIdx++) {
                const st = streams[sIdx];
                if (!st || BackgroundAudioModel.isAndroidStream(st)) continue;
                const sk = String(st.id);
                if (deferMap[String(st.pid)] && root.managedMutedIds[sk]) {
                    nextManaged[sk] = true;
                }
            }
        }
        if (pendingPids.length > 0 && root._observedVisibleIds) {
            for (let vIdx = 0; vIdx < streams.length; vIdx++) {
                const vst = streams[vIdx];
                if (!vst || BackgroundAudioModel.isAndroidStream(vst)) continue;
                const vsk = String(vst.id);
                if (deferMap[String(vst.pid)] && root._observedVisibleIds[vsk]) {
                    nextObservedVisible[vsk] = true;
                }
            }
        }

        root.managedMutedIds = nextManaged;
        root._observedVisibleIds = nextObservedVisible;
        root._pruneManagedNodes(nextManaged, nodeMap);
        root._applyActions(res.actions, nodeMap);
    }

    onStreamNodesChanged: {
        if (root.enabled) {
            root.scheduleSync(40);
        }
    }

    onEnabledChanged: {
        if (enabled) {
            root.scheduleSync(40);
        } else {
            syncDebounceTimer.stop();
            ppidProc.running = false;
            root._ppidLookupQueued = false;
            root._unmuteAllManaged();
            root._ppidCache = ({});
            root._droidloomPid = 0;
            root._droidloomChecked = false;
            root._observedVisibleIds = ({});
        }
    }

    onIsHomeVisibleChanged: root.scheduleSync(40)
    onLockedChanged: root.scheduleSync(40)
    onRecentsActiveChanged: root.scheduleSync(40)
    onDpmsOffChanged: root.scheduleSync(40)

    Component.onCompleted: {
        if (root.enabled) {
            root.scheduleSync(40);
        }
    }

    Component.onDestruction: {
        syncDebounceTimer.stop();
        ppidProc.running = false;
        root._unmuteAllManaged();
        root._observedVisibleIds = ({});
    }

    Connections {
        target: CompositorAdapter
        function onActiveWorkspaceChanged() {
            root.scheduleSync(40);
        }
        function onToplevelsChanged() {
            root.scheduleSync(40);
        }
        function onActiveToplevelChanged() {
            root.scheduleSync(40);
        }
    }

    Connections {
        target: root.tabletWindowService
        ignoreUnknownSignals: true
        function onStashChanged() {
            root.scheduleSync(40);
        }
    }

    Connections {
        target: root.droidloomService
        ignoreUnknownSignals: true
        function onStatusChanged() {
            root._droidloomPid = 0;
            root._droidloomChecked = false;
            root.scheduleSync(40);
        }
    }

    Timer {
        id: syncDebounceTimer
        interval: 40
        repeat: false
        onTriggered: root.sync()
    }

    Process {
        id: ppidProc
        property var _requestedPids: []
        property bool _requestedDl: false
        property bool _merged: false
        stdout: StdioCollector {
            onStreamFinished: {
                ppidProc._merged = true;
                root._mergePpidOutput(text, ppidProc._requestedPids, ppidProc._requestedDl);
                if (root.enabled) {
                    root.sync();
                }
            }
        }
        onExited: function() {
            if (!ppidProc._merged) {
                ppidProc._merged = true;
                root._mergePpidOutput("", ppidProc._requestedPids, ppidProc._requestedDl);
            }
            if (!root.enabled) return;
            if (root._ppidLookupQueued) {
                root._ppidLookupQueued = false;
            }
            root.sync();
        }
    }
}
