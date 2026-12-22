import QtQuick
import QtTest
import Quickshell.Services.UPower
import "../../shell/core"
import "../../shell/core/ListUtil.js" as ListUtil
import "../../shell/core/AppIdentityModel.js" as AppIdentity
import "../../shell/compositor"
import "../../shell/services"

Item {
    id: root
    width: 200
    height: 200

    CommandRunner {
        id: runner
    }

    ChargeLimitService {
        id: chargeLimitSvc
    }

    PowerService {
        id: powerSvc
    }

    TabletWindowService {
        id: tabletWindowSvc
    }

    AppRegistry {
        id: appRegistrySvc
        tabletWindowService: tabletWindowSvc
    }

    TestCase {
        name: "WaveP1PrimitivesTests"

        function init() {
            Config.resetToDefaults();
            Profile.hardwareInputAttached = false;
            CompositorAdapter.selectBackend("mock");
            tabletWindowSvc.reset();
            appRegistrySvc.hasUwsm = false;
            appRegistrySvc.hasSystemdRun = false;
            appRegistrySvc.extraApps = [];
            appRegistrySvc._pendingLaunchIntent = null;
            runner.clearPending();
        }

        function test_listUtilAndDeepMergePreserveArrayLikeObjects() {
            const variantLike = { 0: "alpha", 1: "beta", length: 2 };
            compare(Array.isArray(variantLike), false);
            verify(ListUtil.isListLike(variantLike));
            verify(ListUtil.isListLike(["x"]));
            verify(!ListUtil.isListLike("hello"));
            verify(!ListUtil.isListLike(new String("hello")));
            verify(!ListUtil.isListLike(null));
            verify(!ListUtil.isListLike(undefined));
            verify(!ListUtil.isListLike({ a: 1 }));
            verify(!ListUtil.isListLike({ length: -1 }));
            verify(!ListUtil.isListLike({ length: 1.5 }));

            const arr = ListUtil.toArray(variantLike);
            verify(Array.isArray(arr));
            compare(arr.length, 2);
            compare(arr[0], "alpha");
            compare(arr[1], "beta");

            const merged = Config.deepMerge(
                { items: ["old"], nested: { a: 1, b: 2 } },
                { items: variantLike, nested: { b: 3 } }
            );
            verify(Array.isArray(merged.items));
            compare(merged.items.length, 2);
            compare(merged.items[0], "alpha");
            compare(merged.items[1], "beta");
            compare(merged.nested.a, 1);
            compare(merged.nested.b, 3);
        }

        function test_appIdentityModelStrippingAliasesAndFiveStageMatch() {
            compare(AppIdentity.stripDesktop("  Dev.Zed.Zed.desktop  "), "dev.zed.zed");
            compare(AppIdentity.stem("dev.zed.Zed.desktop"), "zed");
            compare(AppIdentity.execBasename("env FOO=1 /usr/bin/FootClient --arg"), "footclient");

            const fcAliases = AppIdentity.expandAliases("footclient", false);
            verify(fcAliases.indexOf("footclient") >= 0);
            verify(fcAliases.indexOf("foot") >= 0);
            verify(fcAliases.indexOf("org.codeberg.dnkl.foot") >= 0);

            const stemAliases = AppIdentity.expandAliases("dev.zed.Zed.desktop", true);
            verify(stemAliases.indexOf("dev.zed.zed") >= 0);
            verify(stemAliases.indexOf("zed") >= 0);

            const apps = [
                { id: "dev.zed.Zed", name: "Zed", startupWMClass: "dev.zed.Zed", execString: "/usr/bin/zeditor" },
                { id: "org.mozilla.firefox", name: "Firefox", startupWMClass: "Navigator", execString: "/usr/bin/firefox %u" },
                { id: "custom.viewer", name: "Viewer", startupWMClass: "", execString: "env X=1 /opt/bin/picview" }
            ];

            // 1. Exact ID
            compare(AppIdentity.matchApp("dev.zed.Zed", apps).id, "dev.zed.Zed");
            // 2. Case-insensitive / .desktop-stripped ID
            compare(AppIdentity.matchApp("DEV.ZED.ZED.desktop", apps).id, "dev.zed.Zed");
            // 3. startupWMClass
            compare(AppIdentity.matchApp("navigator", apps).id, "org.mozilla.firefox");
            // 4. Lowercase stem
            compare(AppIdentity.matchApp("zed", apps).id, "dev.zed.Zed");
            // 5. execString basename
            compare(AppIdentity.matchApp("picview", apps).id, "custom.viewer");
            compare(AppIdentity.matchApp("nonexistent-app", apps), null);
        }

        function test_logicalMonitorRectNativePortraitVsRotatedLandscape() {
            // Native portrait panel: width < height, transform = 0 -> MUST NOT swap!
            const nativePortrait = CompositorAdapter.logicalMonitorRect({
                name: "DSI-1", x: 10, y: 20, width: 1200, height: 1920, transform: 0
            });
            compare(nativePortrait.width, 1200);
            compare(nativePortrait.height, 1920);
            compare(nativePortrait.x, 10);
            compare(nativePortrait.y, 20);
            compare(nativePortrait.rotated, false);

            // Native portrait rotated 90deg -> landscape!
            const rotatedLandscape = CompositorAdapter.logicalMonitorRect({
                name: "DSI-1", x: 0, y: 0, width: 1200, height: 1920, transform: 1
            });
            compare(rotatedLandscape.width, 1920);
            compare(rotatedLandscape.height, 1200);
            compare(rotatedLandscape.rotated, true);

            // Native landscape rotated 270deg (transform=3) -> portrait!
            const rotatedPortrait = CompositorAdapter.logicalMonitorRect({
                name: "DSI-1", x: 0, y: 0, width: 2400, height: 1600, transform: 3
            });
            compare(rotatedPortrait.width, 1600);
            compare(rotatedPortrait.height, 2400);
            compare(rotatedPortrait.rotated, true);

            // Upside down (transform=2) -> MUST NOT swap!
            const upsideDown = CompositorAdapter.logicalMonitorRect({
                name: "DSI-1", x: 0, y: 0, width: 2400, height: 1600, transform: 2
            });
            compare(upsideDown.width, 2400);
            compare(upsideDown.height, 1600);
            compare(upsideDown.rotated, false);
        }

        function test_chargeLimitTileSubtitle() {
            chargeLimitSvc.supported = false;
            compare(chargeLimitSvc.tileSubtitle, "未対応");

            chargeLimitSvc.supported = true;
            chargeLimitSvc.backend = "threshold";
            chargeLimitSvc.enabled = true;
            chargeLimitSvc.currentLimit = 80;
            compare(chargeLimitSvc.tileSubtitle, "80% 上限");

            chargeLimitSvc.backend = "conservation";
            chargeLimitSvc.enabled = true;
            compare(chargeLimitSvc.tileSubtitle, "保全モード");

            chargeLimitSvc.enabled = false;
            compare(chargeLimitSvc.tileSubtitle, "100%");
        }

        function test_chargeLimitAutoApplyRetryAndPersistence() {
            const sProc = chargeLimitSvc._statusProc;
            const wProc = chargeLimitSvc._setProc;
            const retryTimer = chargeLimitSvc._probeRetryTimer;

            // Reset service internal state cleanly for deterministic testing.
            retryTimer.stop();
            sProc.running = false;
            wProc.running = false;
            wProc.command = [];
            chargeLimitSvc._statusOutBuf = "";
            chargeLimitSvc._setOutBuf = "";
            chargeLimitSvc._autoApplyDone = false;
            chargeLimitSvc._probeRetries = 0;
            chargeLimitSvc._configLoadedSeen = false;
            chargeLimitSvc._lastFeatureEnabled = true;

            // Default chargeLimitActive is false.
            compare(Config.tablet.power.chargeLimitActive, false);
            compare(chargeLimitSvc.desiredActive, false);

            // Simulate config loaded with chargeLimitActive=true and chargeLimitPercent=80.
            Config.loaded = false;
            Config.loadConfigObject({
                profile: "tablet",
                tablet: {
                    power: {
                        chargeLimitEnable: true,
                        chargeLimitActive: true,
                        chargeLimitPercent: 80,
                        sysfsPath: ""
                    }
                }
            });
            compare(chargeLimitSvc.desiredActive, true);
            compare(sProc.running, true);

            // Simulate boot race: first probe unsupported -> retry 1
            chargeLimitSvc._statusOutBuf = JSON.stringify({
                supported: false, backend: "none", limit: 100, enabled: false, writable: false
            });
            sProc.running = false;
            sProc.exited(0, 0);
            compare(chargeLimitSvc._probeRetries, 1);
            compare(retryTimer.running, true);
            compare(chargeLimitSvc._autoApplyDone, false);

            // Simulate udev race: supported but unwritable -> retry 2..5, then stop after 5th retry
            for (let i = 2; i <= 5; i++) {
                chargeLimitSvc._statusOutBuf = JSON.stringify({
                    supported: true, backend: "threshold", limit: 100, enabled: false, writable: false
                });
                sProc.running = false;
                sProc.exited(0, 0);
                compare(chargeLimitSvc._probeRetries, i);
                compare(retryTimer.running, true);
            }
            chargeLimitSvc._statusOutBuf = JSON.stringify({
                supported: true, backend: "threshold", limit: 100, enabled: false, writable: false
            });
            sProc.running = false;
            sProc.exited(0, 0);
            compare(chargeLimitSvc._probeRetries, 5);
            compare(retryTimer.running, false);
            compare(chargeLimitSvc._autoApplyDone, false);

            // Once sysfs becomes writable, auto-apply runs once and sets 80.
            chargeLimitSvc._statusOutBuf = JSON.stringify({
                supported: true, backend: "threshold", limit: 100, enabled: false, writable: true
            });
            sProc.running = false;
            sProc.exited(0, 0);
            compare(chargeLimitSvc._autoApplyDone, true);
            compare(wProc.running, true);
            compare(wProc.command[1], "set");
            compare(wProc.command[2], "80");

            // Subsequent status exit must not auto-apply again.
            wProc.running = false;
            wProc.command = [];
            chargeLimitSvc._statusOutBuf = JSON.stringify({
                supported: true, backend: "threshold", limit: 100, enabled: false, writable: true
            });
            sProc.exited(0, 0);
            compare(wProc.running, false);
            compare(wProc.command.length, 0);

            // setEnabled(false) always persists chargeLimitActive=false even when unwritable.
            chargeLimitSvc.writable = false;
            compare(chargeLimitSvc.setEnabled(false), false);
            compare(Config.tablet.power.chargeLimitActive, false);
            compare(wProc.running, false);

            // setEnabled(true) persists chargeLimitActive=true and invokes helper when writable.
            chargeLimitSvc.writable = true;
            compare(chargeLimitSvc.setEnabled(true), true);
            compare(Config.tablet.power.chargeLimitActive, true);
            compare(wProc.running, true);
            compare(wProc.command[1], "set");
            compare(wProc.command[2], "80");

            // setLimit(100) persists limit=100 and chargeLimitActive=false.
            wProc.running = false;
            compare(chargeLimitSvc.setLimit(100), true);
            compare(Config.tablet.power.chargeLimitPercent, 100);
            compare(Config.tablet.power.chargeLimitActive, false);
            compare(wProc.command[2], "100");

            // setLimit(85) persists limit=85 and chargeLimitActive=true.
            wProc.running = false;
            compare(chargeLimitSvc.setLimit(85), true);
            compare(Config.tablet.power.chargeLimitPercent, 85);
            compare(Config.tablet.power.chargeLimitActive, true);
            compare(wProc.command[2], "85");

            // Clean up stub state so later tests see clean defaults.
            retryTimer.stop();
            sProc.running = false;
            wProc.running = false;
        }

        function test_powerServiceProfileLabelAndFlag() {
            const prev = PowerProfiles.profile;
            try {
                PowerProfiles.profile = PowerProfile.PowerSaver;
                compare(powerSvc.powerProfileLabel, "Power Saver");
                compare(powerSvc.isPerformanceProfile, false);

                PowerProfiles.profile = PowerProfile.Balanced;
                compare(powerSvc.powerProfileLabel, "Balanced");
                compare(powerSvc.isPerformanceProfile, false);

                PowerProfiles.profile = PowerProfile.Performance;
                compare(powerSvc.powerProfileLabel, "Performance");
                compare(powerSvc.isPerformanceProfile, true);
            } finally {
                PowerProfiles.profile = prev;
            }
        }

        function test_commandRunnerFifoCoalesceAndStdout() {
            const results = [];
            const proc = runner._proc;
            verify(proc !== null);

            runner.enqueue(["cmd1"], function(code, out) { results.push("1:" + code + ":" + out); });
            runner.enqueue(["cmd2"], function(code, out) { results.push("2:" + code + ":" + out); });
            runner.coalesce(["coalA"], function(code, out) { results.push("A:" + code + ":" + out); });
            runner.coalesce(["coalB"], function(code, out) { results.push("B:" + code + ":" + out); });
            runner.enqueue(["silent"], function(code, out) { results.push("S:" + code + ":" + out); });

            compare(proc.command[0], "cmd1");
            compare(runner.pendingCount, 3); // cmd2 + silent + coalB (coalA coalesced away)

            proc.stdout.text = "out1";
            proc.stdout.streamFinished();
            proc.exited(0, 0);

            compare(proc.command[0], "cmd2");
            proc.stdout.text = "out2";
            proc.stdout.streamFinished();
            proc.exited(0, 0);

            compare(proc.command[0], "silent");
            // Simulate silent command where stdout collector still holds stale text from cmd2.
            proc.exited(0, 0);

            compare(proc.command[0], "coalB");
            proc.stdout.text = "outB";
            proc.stdout.streamFinished();
            proc.exited(0, 0);

            compare(results, ["1:0:out1", "2:0:out2", "S:0:", "B:0:outB"]);
            compare(runner.busy, false);
            compare(runner.pendingCount, 0);
        }

        function test_launchWithIntentClearsOnResume() {
            Config.loadConfigObject({
                profile: "tablet",
                tablet: { displayMode: "fullscreen" },
                shell: { launchAppsAsSystemdServices: "off" }
            });
            CompositorAdapter.impl.loadFixtureObject({
                monitors: [{ name: "DSI-1", width: 1600, height: 1068, focused: true, activeWorkspaceId: 1 }],
                workspaces: [{ id: 1, name: "1", active: true }],
                toplevels: [
                    { address: "0xfoot1", className: "foot", title: "Foot", workspaceId: 1, fullscreen: true, focused: true }
                ]
            });

            verify(appRegistrySvc.launchWithIntent("footclient", "split"));
            compare(appRegistrySvc._pendingLaunchIntent, null);
        }

        function test_mineralDefaultThemeAndDarkOnlyFlag() {
            compare(Theme.preset, "architectural-mineral");
            compare(Theme.isDarkOnly, true);
            compare(Theme.isMineral, true);
            compare(Theme.radiusPill, 0);
        }
    }
}
