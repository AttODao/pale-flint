import QtQuick
import QtTest
import Quickshell
import Quickshell.Services.Pipewire
import "../../shell/core"
import "../../shell/compositor"
import "../../shell/services"
import "../../shell/core/BackgroundAudioModel.js" as Model

TestCase {
    id: tc
    name: "BackgroundAudio"

    property var lookupCalls: []
    property var nextLookupResult: ""

    BackgroundAudioService {
        id: svc
        _ppidLookupHandler: function(pids, findDl) {
            tc.lookupCalls.push({
                pids: pids ? pids.slice() : [],
                findDl: !!findDl
            });
            return tc.nextLookupResult;
        }
    }

    function _makePwNode(id, nodeName, appName, pid, muted, binaryName) {
        return {
            id: id,
            type: "PipeWire:Interface:Node",
            info: {
                props: {
                    "media.class": "Stream/Output/Audio",
                    "node.name": nodeName,
                    "application.name": appName,
                    "application.process.id": pid,
                    "application.process.binary": binaryName || ""
                },
                params: {
                    Props: [{ mute: !!muted, volume: 1.0 }]
                }
            }
        };
    }

    function _makeLiveNode(id, nodeName, appName, pid, muted, binaryName, mediaClass) {
        return {
            id: id,
            name: nodeName,
            isStream: true,
            properties: {
                "media.class": mediaClass || "Stream/Output/Audio",
                "node.name": nodeName,
                "application.name": appName,
                "application.process.id": pid,
                "application.process.binary": binaryName || ""
            },
            audio: {
                muted: !!muted,
                volume: 1.0
            }
        };
    }

    function init() {
        Config.resetToDefaults();
        Config.loadConfigObject({
            profile: "tablet",
            tablet: {
                muteHiddenApps: true
            }
        });
        Profile.hardwareInputAttached = false;
        CompositorAdapter.selectBackend("mock");
        CompositorAdapter.impl.loadFixtureObject({
            monitors: [{ name: "DSI-1", width: 1600, height: 1068, transform: 0, focused: true, activeWorkspaceId: 1 }],
            workspaces: [
                { id: 1, name: "Home", active: true },
                { id: 2, name: "Browser", active: false },
                { id: 3, name: "Android", active: false }
            ],
            toplevels: [
                { address: "0x2", appId: "floorp", className: "floorp", title: "Floorp", pid: 2000, workspaceId: 2, focused: false },
                { address: "0x3", appId: "moe.low.arc", className: "moe.low.arc", title: "Arcaea", pid: 3000, workspaceId: 3, focused: false }
            ]
        });
        svc.isHomeVisible = false;
        svc.locked = false;
        svc.recentsActive = false;
        svc.dpmsOff = false;
        svc.managedMutedIds = ({});
        svc._observedVisibleIds = ({});
        svc._managedNodesById = ({});
        svc._ppidCache = ({});
        svc._droidloomPid = 0;
        svc._droidloomChecked = false;
        svc.tabletWindowService = null;
        svc.droidloomService = null;
        svc.appRegistry = null;
        Pipewire.nodes.values = [];
        Quickshell.processId = 0;
        tc.lookupCalls = [];
        tc.nextLookupResult = "";
    }

    function cleanup() {
        Pipewire.nodes.values = [];
        Quickshell.processId = 0;
    }

    function _findAction(actions, id) {
        for (var i = 0; i < actions.length; i++) {
            if (actions[i].id === id) return actions[i];
        }
        return null;
    }

    function test_parse_pw_dump_and_exclusions() {
        var dump = JSON.stringify([
            _makePwNode(10, "droidloom.playback.abcd", "droidloom-audio", 3001, false, "droidloom-audio"),
            _makePwNode(20, "Floorp", "Floorp", 2100, false, "floorp"),
            _makePwNode(30, "quickshell", "quickshell", 500, false, ".quickshell-wrapped"),
            _makePwNode(31, "Droidloom volume", "Droidloom volume", 3002, false, ""),
            _makePwNode(32, "speech-dispatcher-espeak-ng", "speech-dispatcher", 600, false, ""),
            _makePwNode(33, "pipewire-pulse", "pipewire", 601, false, ""),
            _makePwNode(34, "wireplumber", "wireplumber", 602, false, ""),
            _makePwNode(35, "libcanberra-event", "libcanberra", 603, false, ""),
            _makePwNode(36, "xdg-desktop-portal-gtk", "xdg-desktop-portal", 604, false, ""),
            _makePwNode(37, "futaba", "futaba", 700, false, "futaba"),
            {
                id: 99,
                type: "PipeWire:Interface:Node",
                info: { props: { "media.class": "Audio/Sink", "node.name": "speakers" } }
            }
        ]);

        var streams = Model.parsePwDump(dump);
        compare(streams.length, 2);
        compare(streams[0].id, 10);
        compare(streams[0].appName, "droidloom-audio");
        compare(streams[1].id, 20);
        compare(streams[1].pid, 2100);
        compare(Model.parsePwDump("not-json").length, 0);

        // Hyprland futaba OSK key-click audio must never be muted as a hidden app.
        verify(Model.isExcludedStream("futaba", "futaba", "futaba", ""));
        verify(Model.isExcludedStream("", "futaba", "", ""));
    }

    function test_parse_ppid_table_and_cycle_safety() {
        var raw =
            "2000 (floorp) S 1 1 1\n" +
            "2050 (Web Content (1)) S 2000 1 1\n" +
            "2100 2050\n" +
            "9000 9001\n" +
            "9001 9000\n";
        var ppidMap = Model.parsePpidTable(raw);
        compare(ppidMap["2000"], 1);
        compare(ppidMap["2050"], 2000);
        compare(ppidMap["2100"], 2050);

        verify(Model.isPidVisible(2100, { "2000": true }, ppidMap));
        verify(!Model.isPidVisible(9000, { "2000": true }, ppidMap));
    }

    function test_home_screen_mutes_android_and_native_streams() {
        var streams = [
            { id: 10, nodeName: "droidloom.playback.1", appName: "droidloom-audio", pid: 3001, muted: false },
            { id: 20, nodeName: "Floorp", appName: "Floorp", pid: 2100, muted: false }
        ];
        var res = Model.evaluateStreams(streams, {
            isHomeVisible: true,
            locked: false,
            recentsActive: false,
            dpmsOff: false,
            activeWorkspaceId: 1,
            toplevels: CompositorAdapter.toplevels,
            ppidMap: { "2100": 2000 },
            droidloomWaylandPid: 3000,
            managedMutedIds: {}
        });
        compare(res.actions.length, 2);
        compare(_findAction(res.actions, 10).mute, true);
        compare(_findAction(res.actions, 20).mute, true);
        verify(res.managedMutedIds["10"]);
        verify(res.managedMutedIds["20"]);
    }

    function test_visible_android_app_unmutes_droidloom_mutes_native() {
        var streams = [
            { id: 10, nodeName: "droidloom.playback.1", appName: "droidloom-audio", pid: 3001, muted: true },
            { id: 20, nodeName: "Floorp", appName: "Floorp", pid: 2100, muted: false }
        ];
        // Match via droidloomWaylandPid
        var resPid = Model.evaluateStreams(streams, {
            isHomeVisible: false,
            locked: false,
            recentsActive: false,
            dpmsOff: false,
            activeWorkspaceId: 3,
            toplevels: CompositorAdapter.toplevels,
            ppidMap: { "2100": 2000 },
            droidloomWaylandPid: 3000,
            managedMutedIds: { "10": true }
        });
        compare(_findAction(resPid.actions, 10).mute, false);
        compare(_findAction(resPid.actions, 20).mute, true);
        verify(!resPid.managedMutedIds["10"]);
        verify(resPid.managedMutedIds["20"]);

        // Match via androidAppIds stripping "droidloom-" prefix and ".desktop" suffix
        var resId = Model.evaluateStreams(streams, {
            isHomeVisible: false,
            locked: false,
            recentsActive: false,
            dpmsOff: false,
            activeWorkspaceId: 3,
            toplevels: CompositorAdapter.toplevels,
            ppidMap: { "2100": 2000 },
            droidloomWaylandPid: 0,
            androidAppIds: { "droidloom-moe.low.arc.desktop": true },
            managedMutedIds: { "10": true }
        });
        compare(_findAction(resId.actions, 10).mute, false);
        compare(_findAction(resId.actions, 20).mute, true);
    }

    function test_visible_native_child_pid_unmutes_native_mutes_droidloom() {
        var streams = [
            { id: 10, nodeName: "droidloom.playback.1", appName: "droidloom-audio", pid: 3001, muted: false },
            { id: 20, nodeName: "Floorp", appName: "Floorp", pid: 2100, muted: true }
        ];
        var res = Model.evaluateStreams(streams, {
            isHomeVisible: false,
            locked: false,
            recentsActive: false,
            dpmsOff: false,
            activeWorkspaceId: 2,
            toplevels: CompositorAdapter.toplevels,
            ppidMap: { "2100": 2050, "2050": 2000 },
            droidloomWaylandPid: 3000,
            managedMutedIds: { "20": true }
        });
        compare(_findAction(res.actions, 10).mute, true);
        compare(_findAction(res.actions, 20).mute, false);
    }

    function test_recents_lock_and_dpms_mute_then_restore() {
        var streamsUnmuted = [
            { id: 20, nodeName: "Floorp", appName: "Floorp", pid: 2100, muted: false }
        ];
        var streamsMuted = [
            { id: 20, nodeName: "Floorp", appName: "Floorp", pid: 2100, muted: true }
        ];

        // Recents active -> mute, closing Recents -> restore
        var r1 = Model.evaluateStreams(streamsUnmuted, {
            recentsActive: true,
            activeWorkspaceId: 2,
            toplevels: CompositorAdapter.toplevels,
            ppidMap: { "2100": 2000 },
            managedMutedIds: {}
        });
        compare(_findAction(r1.actions, 20).mute, true);
        var r2 = Model.evaluateStreams(streamsMuted, {
            recentsActive: false,
            activeWorkspaceId: 2,
            toplevels: CompositorAdapter.toplevels,
            ppidMap: { "2100": 2000 },
            managedMutedIds: r1.managedMutedIds
        });
        compare(_findAction(r2.actions, 20).mute, false);

        // LockScreen active -> mute, unlock -> restore
        var l1 = Model.evaluateStreams(streamsUnmuted, {
            locked: true,
            activeWorkspaceId: 2,
            toplevels: CompositorAdapter.toplevels,
            ppidMap: { "2100": 2000 },
            managedMutedIds: {}
        });
        compare(_findAction(l1.actions, 20).mute, true);
        var l2 = Model.evaluateStreams(streamsMuted, {
            locked: false,
            activeWorkspaceId: 2,
            toplevels: CompositorAdapter.toplevels,
            ppidMap: { "2100": 2000 },
            managedMutedIds: l1.managedMutedIds
        });
        compare(_findAction(l2.actions, 20).mute, false);

        // DPMS off -> mute, wake -> restore
        var d1 = Model.evaluateStreams(streamsUnmuted, {
            dpmsOff: true,
            activeWorkspaceId: 2,
            toplevels: CompositorAdapter.toplevels,
            ppidMap: { "2100": 2000 },
            managedMutedIds: {}
        });
        compare(_findAction(d1.actions, 20).mute, true);
        var d2 = Model.evaluateStreams(streamsMuted, {
            dpmsOff: false,
            activeWorkspaceId: 2,
            toplevels: CompositorAdapter.toplevels,
            ppidMap: { "2100": 2000 },
            managedMutedIds: d1.managedMutedIds
        });
        compare(_findAction(d2.actions, 20).mute, false);
    }

    function test_user_muted_stream_never_unmuted() {
        var streams = [
            { id: 20, nodeName: "Floorp", appName: "Floorp", pid: 2100, muted: true }
        ];
        // Hidden while already user-muted -> no action, not tracked in managedMutedIds
        var r1 = Model.evaluateStreams(streams, {
            isHomeVisible: true,
            activeWorkspaceId: 1,
            toplevels: CompositorAdapter.toplevels,
            ppidMap: { "2100": 2000 },
            managedMutedIds: {}
        });
        compare(r1.actions.length, 0);
        verify(!r1.managedMutedIds["20"]);

        // Becomes visible again -> still NOT unmuted
        var r2 = Model.evaluateStreams(streams, {
            isHomeVisible: false,
            activeWorkspaceId: 2,
            toplevels: CompositorAdapter.toplevels,
            ppidMap: { "2100": 2000 },
            managedMutedIds: r1.managedMutedIds
        });
        compare(r2.actions.length, 0);
    }

    function test_stashed_and_special_workspace_windows_are_hidden() {
        var streams = [
            { id: 20, nodeName: "Floorp", appName: "Floorp", pid: 2100, muted: false },
            { id: 40, nodeName: "SpecialApp", appName: "SpecialApp", pid: 4000, muted: false }
        ];
        var res = Model.evaluateStreams(streams, {
            isHomeVisible: false,
            activeWorkspaceId: 2,
            stashedAddresses: { "0x2": true },
            toplevels: [
                { address: "0x2", appId: "floorp", pid: 2000, workspaceId: 2, workspaceName: "2" },
                { address: "0x4", appId: "special", pid: 4000, workspaceId: -99, workspaceName: "special:pf-slideover" }
            ],
            ppidMap: { "2100": 2000 },
            managedMutedIds: {}
        });
        compare(res.actions.length, 2);
        compare(_findAction(res.actions, 20).mute, true);
        compare(_findAction(res.actions, 40).mute, true);
    }

    function test_extract_streams_and_ppid_cache_helpers() {
        var liveNodes = [
            _makeLiveNode(10, "droidloom.playback.abcd", "droidloom-audio", 3001, false, "droidloom-audio"),
            _makeLiveNode(20, "Floorp", "Floorp", 2100, false, "floorp"),
            _makeLiveNode(30, "quickshell", "quickshell", 500, false, ".quickshell-wrapped"),
            _makeLiveNode(40, "Mic", "Firefox", 2100, false, "firefox", "Stream/Input/Audio"),
            { id: 99, name: "speakers", isStream: false, properties: { "media.class": "Audio/Sink" }, audio: { muted: false } }
        ];
        var extracted = Model.extractStreamsFromNodes(liveNodes);
        compare(extracted.length, 2);
        compare(extracted[0].id, 10);
        compare(extracted[1].id, 20);
        compare(extracted[1].pid, 2100);

        // Only non-Droidloom unmapped PIDs trigger lookup.
        compare(Model.findUnmappedStreamPids(extracted, {}), [2100]);
        compare(Model.findUnmappedStreamPids(extracted, { "2100": 2000 }).length, 0);

        // Stale PIDs unreachable from active streams are evicted.
        var pruned = Model.prunePpidCache({ "2100": 2050, "2050": 2000, "2000": 1, "9999": 1 }, [extracted[1]]);
        compare(pruned["2100"], 2050);
        compare(pruned["2050"], 2000);
        compare(pruned["2000"], 1);
        compare(pruned["9999"], undefined);
    }

    function test_extract_streams_skips_unready_nodes() {
        var unready = _makeLiveNode(61, "Unready", "Unready", 2200, false, "unready");
        unready.ready = false;
        var ready = _makeLiveNode(62, "Ready", "Ready", 2300, false, "ready");
        ready.ready = true;
        var nodes = [
            _makeLiveNode(60, "Floorp", "Floorp", 2100, false, "floorp"),
            unready,
            ready
        ];

        // Nodes whose ready flag is false (initial PipeWire sync incomplete) are skipped,
        // while ready === true and ready === undefined are both included.
        var extracted = Model.extractStreamsFromNodes(nodes);
        compare(extracted.length, 2);
        compare(extracted[0].id, 60);
        compare(extracted[1].id, 62);
    }

    function test_service_in_process_mute_lazy_ppid_and_disable_unmutes() {
        verify(svc.enabled);
        CompositorAdapter.focusWorkspace(2, true);

        var dlNode = _makeLiveNode(10, "droidloom.playback.abcd", "droidloom-audio", 3001, false, "droidloom-audio");
        var floorpNode = _makeLiveNode(20, "Floorp", "Floorp", 2100, false, "floorp");
        var qsNode = _makeLiveNode(30, "quickshell", "quickshell", 500, false, ".quickshell-wrapped");

        // When locked/DPMS-off (allAppsHidden == true), mute immediately with ZERO /proc lookups.
        svc.dpmsOff = true;
        Pipewire.nodes.values = [dlNode, floorpNode, qsNode];
        svc.sync();
        compare(tc.lookupCalls.length, 0);
        compare(dlNode.audio.muted, true);
        compare(floorpNode.audio.muted, true);
        compare(qsNode.audio.muted, false);
        verify(svc.managedMutedIds["10"]);
        verify(svc.managedMutedIds["20"]);

        // Wake while workspace 2 (Floorp) is active: lazy lookup runs ONCE for pid 2100 + droidloom.
        tc.nextLookupResult = "DROIDLOOM_PID:3000\nPPID:2100 2000\nPPID:2000 1\n";
        svc.dpmsOff = false;
        svc.sync();
        compare(tc.lookupCalls.length, 1);
        compare(tc.lookupCalls[0].pids, [2100]);
        compare(tc.lookupCalls[0].findDl, true);
        compare(dlNode.audio.muted, true);
        compare(floorpNode.audio.muted, false);
        verify(svc.managedMutedIds["10"]);
        verify(!svc.managedMutedIds["20"]);

        // Subsequent sync with cached PID performs ZERO additional /proc lookups.
        tc.lookupCalls = [];
        svc.sync();
        compare(tc.lookupCalls.length, 0);

        // Removing Floorp stream evicts its cached PPID ancestry.
        Pipewire.nodes.values = [dlNode, qsNode];
        svc.sync();
        compare(svc._ppidCache["2100"], undefined);
        compare(svc._ppidCache["2000"], undefined);

        // Disabling muteHiddenApps unmutes all managed nodes in-process.
        Config.loadConfigObject({
            profile: "tablet",
            tablet: { muteHiddenApps: false }
        });
        verify(!svc.enabled);
        compare(dlNode.audio.muted, false);
        compare(Object.keys(svc.managedMutedIds).length, 0);
    }

    function test_shell_pid_excluded_from_visibility_and_ppid_walk() {
        var streams = [
            { id: 50, nodeName: "HiddenChild", appName: "HiddenChild", pid: 900, muted: false },
            { id: 51, nodeName: "VisibleLaunched", appName: "VisibleLaunched", pid: 700, muted: false },
            { id: 52, nodeName: "VisibleGrandchild", appName: "VisibleGrandchild", pid: 710, muted: false }
        ];
        var ppidMap = {
            "900": 500,
            "700": 500,
            "710": 700
        };
        var res = Model.evaluateStreams(streams, {
            isHomeVisible: false,
            activeWorkspaceId: 2,
            shellPid: 500,
            toplevels: [
                { address: "0x5", appId: "cc.attodao.PaleFlint.Settings", pid: 500, workspaceId: 2, workspaceName: "2" },
                { address: "0x7", appId: "visible-app", pid: 700, workspaceId: 2, workspaceName: "2" }
            ],
            ppidMap: ppidMap,
            managedMutedIds: {}
        });

        verify(!res.visiblePids["500"]);
        verify(res.visiblePids["700"]);
        compare(res.actions.length, 1);
        compare(res.actions[0].id, 50);
        compare(res.actions[0].mute, true);

        // Even if shellPid is already present in visiblePidsMap, PPID walk must stop at shellPid.
        verify(!Model.isPidVisible(900, { "500": true }, { "900": 500 }, 500));
        verify(Model.isPidVisible(710, { "500": true, "700": true }, ppidMap, 500));

        // Service integration: passes Quickshell.processId into evaluateStreams and mutates node directly.
        Quickshell.processId = 500;
        CompositorAdapter.impl.loadFixtureObject({
            monitors: [{ name: "DSI-1", width: 1600, height: 1068, transform: 0, focused: true, activeWorkspaceId: 2 }],
            workspaces: [{ id: 2, name: "Work", active: true }],
            toplevels: [
                { address: "0x5", appId: "cc.attodao.PaleFlint.Settings", className: "cc.attodao.PaleFlint.Settings", title: "Settings", pid: 500, workspaceId: 2, focused: true }
            ]
        });
        svc.managedMutedIds = ({});
        svc._managedNodesById = ({});
        var childNode = _makeLiveNode(50, "HiddenChild", "HiddenChild", 900, false, "hidden-child");
        tc.nextLookupResult = "PPID:900 500\n";
        Pipewire.nodes.values = [childNode];
        svc.sync();
        compare(childNode.audio.muted, true);
    }

    function test_waydroid_audio_stream_and_android_toplevel_muting() {
        var streams = [
            { id: 40, nodeName: "waydroid.playback.arc", appName: "waydroid-audio", pid: 4000, muted: false },
            { id: 41, nodeName: "Floorp", appName: "Floorp", pid: 2100, muted: false }
        ];
        var toplevels = [
            { address: "0x40", appId: "waydroid.moe.low.arc", className: "waydroid.moe.low.arc", title: "Arcaea", pid: 4000, workspaceId: 3, workspaceName: "3", focused: true },
            { address: "0x41", appId: "floorp", className: "floorp", title: "Floorp", pid: 2100, workspaceId: 2, workspaceName: "2" }
        ];

        // Home screen visible -> the Waydroid audio stream and the native stream are both muted.
        var hidden = Model.evaluateStreams(streams, {
            isHomeVisible: true,
            locked: false,
            recentsActive: false,
            dpmsOff: false,
            activeWorkspaceId: 3,
            toplevels: toplevels,
            ppidMap: { "2100": 2000 },
            androidAppIds: { "waydroid.moe.low.arc.desktop": true },
            managedMutedIds: {}
        });
        compare(_findAction(hidden.actions, 40).mute, true);
        compare(_findAction(hidden.actions, 41).mute, true);
        verify(hidden.managedMutedIds["40"]);
        verify(hidden.managedMutedIds["41"]);
        compare(hidden.hasVisibleAndroid, false);

        // The Waydroid app window visible on the active workspace -> its stream is unmuted
        // while the hidden native app stream stays muted.
        var visible = Model.evaluateStreams(
            [
                { id: 40, nodeName: "waydroid.playback.arc", appName: "waydroid-audio", pid: 4000, muted: true },
                { id: 41, nodeName: "Floorp", appName: "Floorp", pid: 2100, muted: false }
            ],
            {
                isHomeVisible: false,
                locked: false,
                recentsActive: false,
                dpmsOff: false,
                activeWorkspaceId: 3,
                toplevels: toplevels,
                ppidMap: { "2100": 2000 },
                androidAppIds: { "waydroid.moe.low.arc.desktop": true },
                managedMutedIds: { "40": true }
            }
        );
        compare(_findAction(visible.actions, 40).mute, false);
        compare(_findAction(visible.actions, 41).mute, true);
        compare(visible.hasVisibleAndroid, true);
        verify(!visible.managedMutedIds["40"]);
        verify(visible.managedMutedIds["41"]);

        // Full-UI fallback: an exact "Waydroid" className/appId toplevel must still be
        // recognized as Android even when androidAppIds is empty (no waydroid.<pkg> ids).
        var fullUiToplevels = [
            { address: "0x42", appId: "Waydroid", className: "Waydroid", title: "Waydroid", pid: 4001, workspaceId: 4, workspaceName: "4", focused: true },
            { address: "0x43", appId: "floorp", className: "floorp", title: "Floorp", pid: 2100, workspaceId: 2, workspaceName: "2" }
        ];
        verify(Model.isAndroidToplevel(fullUiToplevels[0], 0, {}));
        verify(Model.isAndroidToplevel({ appId: "waydroid", className: "waydroid" }, 0, {}));
        verify(!Model.isAndroidToplevel(fullUiToplevels[1], 0, {}));

        var fullUiVisible = Model.evaluateStreams(
            [
                { id: 42, nodeName: "Waydroid", appName: "Waydroid", pid: 4001, muted: true },
                { id: 43, nodeName: "Floorp", appName: "Floorp", pid: 2100, muted: false }
            ],
            {
                isHomeVisible: false,
                locked: false,
                recentsActive: false,
                dpmsOff: false,
                activeWorkspaceId: 4,
                toplevels: fullUiToplevels,
                ppidMap: { "2100": 2000 },
                androidAppIds: {},
                managedMutedIds: { "42": true }
            }
        );
        compare(_findAction(fullUiVisible.actions, 42).mute, false);
        compare(_findAction(fullUiVisible.actions, 43).mute, true);
        compare(fullUiVisible.hasVisibleAndroid, true);
        verify(!fullUiVisible.managedMutedIds["42"]);
        verify(fullUiVisible.managedMutedIds["43"]);
    }

    function test_stale_premuted_waydroid_stream_is_unmuted_when_visible() {
        var toplevels = [
            { address: "0x40", appId: "waydroid.moe.low.arc", className: "waydroid.moe.low.arc", title: "Arcaea", pid: 4000, workspaceId: 3, workspaceName: "3", focused: true }
        ];

        // A fresh shell session (observedVisibleIds empty) finds the Waydroid stream
        // already muted in PipeWire by a previous pale-flint instance.
        var res = Model.evaluateStreams(
            [{ id: 40, nodeName: "waydroid.playback.arc", appName: "waydroid-audio", pid: 4000, muted: true }],
            {
                isHomeVisible: false,
                locked: false,
                recentsActive: false,
                dpmsOff: false,
                activeWorkspaceId: 3,
                toplevels: toplevels,
                androidAppIds: { "waydroid.moe.low.arc.desktop": true },
                managedMutedIds: {},
                observedVisibleIds: {}
            }
        );

        var act = _findAction(res.actions, 40);
        verify(act !== null);
        compare(act.mute, false);
        verify(res.observedVisibleIds["40"]);
        verify(!res.managedMutedIds["40"]);
        compare(res.hasVisibleAndroid, true);
    }

    function test_manual_user_mute_while_visible_is_respected() {
        var toplevels = [
            { address: "0x40", appId: "waydroid.moe.low.arc", className: "waydroid.moe.low.arc", title: "Arcaea", pid: 4000, workspaceId: 3, workspaceName: "3", focused: true }
        ];
        var baseCtx = {
            isHomeVisible: false,
            locked: false,
            recentsActive: false,
            dpmsOff: false,
            activeWorkspaceId: 3,
            toplevels: toplevels,
            androidAppIds: { "waydroid.moe.low.arc.desktop": true }
        };

        // Stream 40 was already observed visible during this shell session.
        var userMuted = Model.evaluateStreams(
            [{ id: 40, nodeName: "waydroid.playback.arc", appName: "waydroid-audio", pid: 4000, muted: true }],
            Object.assign({}, baseCtx, {
                managedMutedIds: {},
                observedVisibleIds: { "40": true }
            })
        );
        compare(userMuted.actions.length, 0);
        verify(userMuted.observedVisibleIds["40"]);

        // Hide the Android window: the explicit mute must not be touched, and the
        // observed-visible marker survives while the stream is muted.
        var hidden = Model.evaluateStreams(
            [{ id: 40, nodeName: "waydroid.playback.arc", appName: "waydroid-audio", pid: 4000, muted: true }],
            Object.assign({}, baseCtx, {
                isHomeVisible: true,
                managedMutedIds: userMuted.managedMutedIds,
                observedVisibleIds: userMuted.observedVisibleIds
            })
        );
        compare(hidden.actions.length, 0);
        verify(hidden.observedVisibleIds["40"]);

        // Show it again: still no unmute.
        var shown = Model.evaluateStreams(
            [{ id: 40, nodeName: "waydroid.playback.arc", appName: "waydroid-audio", pid: 4000, muted: true }],
            Object.assign({}, baseCtx, {
                managedMutedIds: hidden.managedMutedIds,
                observedVisibleIds: hidden.observedVisibleIds
            })
        );
        compare(shown.actions.length, 0);
        verify(shown.observedVisibleIds["40"]);
    }

    function test_disappeared_stream_prunes_observed_visible_ids() {
        var toplevels = [
            { address: "0x40", appId: "waydroid.moe.low.arc", className: "waydroid.moe.low.arc", title: "Arcaea", pid: 4000, workspaceId: 3, workspaceName: "3", focused: true }
        ];
        var baseCtx = {
            isHomeVisible: false,
            locked: false,
            recentsActive: false,
            dpmsOff: false,
            activeWorkspaceId: 3,
            toplevels: toplevels,
            androidAppIds: { "waydroid.moe.low.arc.desktop": true },
            managedMutedIds: {}
        };

        var first = Model.evaluateStreams(
            [{ id: 40, nodeName: "waydroid.playback.arc", appName: "waydroid-audio", pid: 4000, muted: false }],
            Object.assign({}, baseCtx, { observedVisibleIds: {} })
        );
        verify(first.observedVisibleIds["40"]);

        // Stream 40 disappears (app closed); only stream 41 remains.
        var gone = Model.evaluateStreams(
            [{ id: 41, nodeName: "waydroid.playback.other", appName: "waydroid-audio", pid: 4000, muted: false }],
            Object.assign({}, baseCtx, { observedVisibleIds: first.observedVisibleIds })
        );
        verify(!gone.observedVisibleIds["40"]);
        verify(gone.observedVisibleIds["41"]);

        // PipeWire recycled node id 40 for a new stale-muted stream: it must be
        // recovered exactly like a never-seen stream.
        var recycled = Model.evaluateStreams(
            [{ id: 40, nodeName: "waydroid.playback.arc", appName: "waydroid-audio", pid: 4000, muted: true }],
            Object.assign({}, baseCtx, { observedVisibleIds: gone.observedVisibleIds })
        );
        var act = _findAction(recycled.actions, 40);
        verify(act !== null);
        compare(act.mute, false);
        verify(recycled.observedVisibleIds["40"]);
    }

    function test_service_unmutes_stale_waydroid_stream_then_respects_manual_mute() {
        CompositorAdapter.impl.loadFixtureObject({
            monitors: [{ name: "DSI-1", width: 1600, height: 1068, transform: 0, focused: true, activeWorkspaceId: 3 }],
            workspaces: [{ id: 3, name: "Android", active: true }],
            toplevels: [
                { address: "0x40", appId: "waydroid.moe.low.arc", className: "waydroid.moe.low.arc", title: "Arcaea", pid: 4000, workspaceId: 3, focused: true }
            ]
        });
        svc.isHomeVisible = false;
        svc.managedMutedIds = ({});
        svc._observedVisibleIds = ({});
        svc._managedNodesById = ({});

        var androidNode = _makeLiveNode(40, "waydroid.playback.arc", "waydroid-audio", 4000, true, "waydroid-audio");
        Pipewire.nodes.values = [androidNode];

        // First sync while the Android window is visible recovers the stale mute.
        svc.sync();
        compare(androidNode.audio.muted, false);
        verify(svc._observedVisibleIds["40"]);

        // The user mutes the stream manually while the window stays visible.
        androidNode.audio.muted = true;
        svc.sync();
        compare(androidNode.audio.muted, true);

        // Hide -> show cycle must not unmute the user's explicit mute.
        svc.isHomeVisible = true;
        svc.sync();
        compare(androidNode.audio.muted, true);
        svc.isHomeVisible = false;
        svc.sync();
        compare(androidNode.audio.muted, true);
        verify(svc._observedVisibleIds["40"]);
    }

    function test_toggling_mute_hidden_apps_preserves_manual_waydroid_mute() {
        CompositorAdapter.impl.loadFixtureObject({
            monitors: [{ name: "DSI-1", width: 1600, height: 1068, transform: 0, focused: true, activeWorkspaceId: 3 }],
            workspaces: [{ id: 3, name: "Android", active: true }],
            toplevels: [
                { address: "0x41", appId: "waydroid.moe.low.arc", className: "waydroid.moe.low.arc", title: "Arcaea", pid: 4000, workspaceId: 3, focused: true }
            ]
        });
        svc.isHomeVisible = false;

        var androidNode = _makeLiveNode(41, "waydroid.playback.arc", "waydroid-audio", 4000, true, "waydroid-audio");
        Pipewire.nodes.values = [androidNode];

        // First sync recovers the stale mute and records the stream as observed visible.
        svc.sync();
        compare(androidNode.audio.muted, false);
        verify(svc._observedVisibleIds["41"]);

        // The user mutes the stream manually while the Android window stays visible.
        androidNode.audio.muted = true;
        svc.sync();
        compare(androidNode.audio.muted, true);

        // Disabling muteHiddenApps (e.g. attaching/detaching a keyboard in the same
        // shell session) must not wipe the observed-visible latch, so re-enabling it
        // must not treat the user's explicit mute as a stale pre-mute.
        Config.loadConfigObject({
            profile: "tablet",
            tablet: { muteHiddenApps: false }
        });
        verify(!svc.enabled);
        compare(androidNode.audio.muted, true);
        verify(svc._observedVisibleIds["41"]);

        Config.loadConfigObject({
            profile: "tablet",
            tablet: { muteHiddenApps: true }
        });
        verify(svc.enabled);
        svc.sync();
        compare(androidNode.audio.muted, true);
        verify(svc._observedVisibleIds["41"]);
    }
}
