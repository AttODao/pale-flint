import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/compositor"
import "../../shell/services"
import "../../shell/core/GameModePolicy.js" as Policy

TestCase {
    id: tc
    name: "GameMode"

    GameModeService {
        id: svc
    }

    SignalSpy {
        id: armedSpy
        target: svc
        signalName: "doubleSwipeArmed"
    }

    function init() {
        Config.resetToDefaults();
        Config.loadConfigObject({
            profile: "tablet",
            tablet: {
                gameMode: {
                    enable: true,
                    autoAppPatterns: ["arcaea", "genshin", "starrail", "honkers", "steam_app_", "gamescope"],
                    autoOnFullscreen: false,
                    requireDoubleSwipe: true,
                    doubleSwipeWindowMs: 2500,
                    suppressToasts: true
                }
            }
        });
        CompositorAdapter.selectBackend("mock");
        CompositorAdapter.impl.loadFixtureObject({
            monitors: [{ name: "DSI-1", width: 1600, height: 1068, transform: 0, focused: true, activeWorkspaceId: 1 }],
            workspaces: [{ id: 1, name: "Main", active: true }],
            toplevels: [
                { address: "0x1", appId: "firefox", title: "Browser", fullscreen: false, focused: true },
                { address: "0x2", appId: "moe.low.arc", title: "Arcaea", fullscreen: true, focused: false },
                { address: "0x3", appId: "starrail.exe", title: "Honkai: Star Rail", fullscreen: true, focused: false },
                { address: "0x4", appId: "com.PigeonGames.Phigros", title: "Phigros", contentType: "game", fullscreen: false, focused: false },
                { address: "0x5", appId: "com.SEGA.pjsekai", title: "Project SEKAI", lastIpcObject: { "class": "com.SEGA.pjsekai", contentType: 3 }, fullscreen: false, focused: false }
            ]
        });
        svc.resetGuard();
        armedSpy.clear();
    }

    function test_auto_app_pattern_matching() {
        verify(!Policy.matchesGameApp({ appId: "firefox", title: "Browser" }));
        verify(Policy.matchesGameApp({ appId: "moe.low.arc", title: "Arcaea" }));
        verify(Policy.matchesGameApp({ appId: "genshinimpact.exe", title: "Genshin Impact" }));
        verify(Policy.matchesGameApp({ appId: "starrail", title: "Star Rail" }));
        verify(Policy.matchesGameApp({ appId: "steam_app_12345", title: "Game" }));
    }

    function test_service_auto_activates_and_suppresses_toasts() {
        verify(!svc.active);
        verify(!svc.suppressToasts);

        CompositorAdapter.focusToplevel("0x2");
        verify(svc.autoActive);
        verify(svc.active);
        verify(svc.suppressToasts);

        CompositorAdapter.focusToplevel("0x1");
        verify(!svc.autoActive);
        verify(!svc.active);
        verify(!svc.suppressToasts);
    }

    function test_double_swipe_arming_expiry_and_unlock() {
        Config.loadConfigObject({
            profile: "tablet",
            tablet: {
                gameMode: {
                    enable: true,
                    autoAppPatterns: ["arcaea"],
                    requireDoubleSwipe: true,
                    suppressTouchGestures: false,
                    doubleSwipeWindowMs: 2500,
                    suppressToasts: true
                }
            }
        });
        verify(!svc.suppressTouchGestures);

        // Inactive -> edge gestures allowed immediately
        verify(svc.checkEdgeGesture("dock:peek", 1000));
        compare(armedSpy.count, 0);

        // Enable manually
        svc.setManual("on");
        verify(svc.active);
        verify(svc.suppressToasts);

        // First swipe arms and blocks
        verify(!svc.checkEdgeGesture("dock:peek", 2000));
        compare(armedSpy.count, 1);

        // Different action re-arms instead of unlocking
        verify(!svc.checkEdgeGesture("home:show", 2500));
        compare(armedSpy.count, 2);

        // Second matching swipe within 2500ms unlocks and allows!
        verify(svc.checkEdgeGesture("home:show", 4000));
        compare(armedSpy.count, 2);

        // Next swipe after unlock must arm again
        verify(!svc.checkEdgeGesture("panel:quick-settings", 5000));
        compare(armedSpy.count, 3);

        // Expired after > 2500ms -> re-arms and blocks again
        verify(!svc.checkEdgeGesture("panel:quick-settings", 8000));
        compare(armedSpy.count, 4);

        // Confirm within window -> allows
        verify(svc.checkEdgeGesture("panel:quick-settings", 9200));

        svc.setManual("off");
        verify(!svc.active);
    }

    function test_desktop_auto_enable_gate() {
        Config.loadConfigObject({
            profile: "desktop",
            tablet: {
                gameMode: {
                    enable: true,
                    autoAppPatterns: ["arcaea"],
                    desktopAutoEnable: false
                }
            }
        });
        CompositorAdapter.focusToplevel("0x2");
        verify(!svc.autoActive);
        verify(!svc.active);

        Config.loadConfigObject({
            profile: "desktop",
            tablet: {
                gameMode: {
                    enable: true,
                    autoAppPatterns: ["arcaea"],
                    desktopAutoEnable: true
                }
            }
        });
        verify(svc.autoActive);
        verify(svc.active);
    }

    function test_double_swipe_single_guard_no_deadlock() {
        Config.loadConfigObject({
            profile: "tablet",
            tablet: {
                gameMode: {
                    enable: true,
                    autoAppPatterns: ["arcaea"],
                    requireDoubleSwipe: true,
                    suppressTouchGestures: false,
                    doubleSwipeWindowMs: 2500,
                    suppressToasts: true
                }
            }
        });
        // Focus Arcaea so Game Mode auto-activates on tablet.
        CompositorAdapter.focusToplevel("0x2");
        verify(svc.active);

        // Single-guard flow per gesture: first swipe blocks & arms, second matching swipe unlocks.
        var actions = [
            "home:show",
            "recents:toggle",
            "dock:peek",
            "slideover:show",
            "bar:peek",
            "panel:notifications",
            "panel:quick-settings",
            "mru:switch",
            "corner-bl",
            "corner-br"
        ];
        var ts = 10000;
        for (var i = 0; i < actions.length; i++) {
            var act = actions[i];
            svc.resetGuard();
            armedSpy.clear();
            verify(!svc.checkEdgeGesture(act, ts));
            compare(armedSpy.count, 1);
            verify(svc.checkEdgeGesture(act, ts + 500));
            compare(armedSpy.count, 1);
            ts += 4000;
        }
    }

    function test_fullscreen_gestures_hard_blocked_in_game_mode() {
        // Inactive -> allowed.
        verify(!svc.isFullscreenGestureBlocked());
        verify(svc.checkFullscreenGesture("gesture:swipe-h"));
        verify(svc.checkFullscreenGesture("gesture:home-3f"));
        verify(svc.checkFullscreenGesture("mru:switch"));

        // Auto-activate via Arcaea.
        CompositorAdapter.focusToplevel("0x2");
        verify(svc.active);
        verify(svc.isFullscreenGestureBlocked());

        // Repeated calls are hard-blocked with zero arming or double-swipe bypass.
        var fsActions = ["gesture:swipe-h", "gesture:home-3f", "mru:switch"];
        for (var i = 0; i < fsActions.length; i++) {
            var act = fsActions[i];
            var res = Policy.evaluateFullscreenGesture(act, { active: true, blockFullscreenGestures: true });
            verify(!res.allow);
            verify(!res.armed);
            verify(res.blocked);
            verify(!svc.checkFullscreenGesture(act));
            verify(!svc.checkFullscreenGesture(act));
            verify(!svc.checkFullscreenGesture(act));
        }
        compare(armedSpy.count, 0);

        // Edge gestures retain canonicalized double-swipe escape when suppressTouchGestures is false.
        Config.loadConfigObject({
            profile: "tablet",
            tablet: {
                gameMode: {
                    enable: true,
                    autoAppPatterns: ["arcaea"],
                    blockFullscreenGestures: true,
                    requireDoubleSwipe: true,
                    suppressTouchGestures: false
                }
            }
        });
        verify(!svc.checkEdgeGesture("home:show", 20000));
        compare(armedSpy.count, 1);
        verify(svc.checkEdgeGesture("home:show", 20500));
        compare(armedSpy.count, 1);

        // Explicit opt-out allows fullscreen gestures again.
        Config.loadConfigObject({
            profile: "tablet",
            tablet: {
                gameMode: {
                    enable: true,
                    autoAppPatterns: ["arcaea"],
                    blockFullscreenGestures: false,
                    requireDoubleSwipe: true
                }
            }
        });
        verify(svc.active);
        verify(!svc.isFullscreenGestureBlocked());
        verify(svc.checkFullscreenGesture("gesture:swipe-h"));
        verify(svc.checkFullscreenGesture("gesture:home-3f"));
    }

    function test_qvariant_like_auto_app_patterns() {
        var variantPatterns = {
            length: 2,
            0: "customgame",
            1: "othergame"
        };
        verify(!Array.isArray(variantPatterns));
        verify(Policy.matchesGameApp({ appId: "customgame.bin", title: "My Game" }, variantPatterns));
        verify(!Policy.matchesGameApp({ appId: "firefox", title: "Browser" }, variantPatterns));
    }

    function test_contentType_game_auto_activation() {
        verify(Policy.isGameContentType({ contentType: "game" }));
        verify(Policy.isGameContentType({ contentType: "GAME" }));
        verify(!Policy.isGameContentType({ contentType: "none" }));
        verify(!Policy.isGameContentType({ contentType: "video" }));
        verify(!Policy.isGameContentType({ appId: "firefox" }));
        verify(!Policy.isGameContentType(null));

        // Activates on contentType === "game" regardless of autoAppPatterns or fullscreen.
        verify(Policy.shouldAutoActivate(
            { appId: "com.PigeonGames.Phigros", title: "Phigros", contentType: "game", fullscreen: false },
            { enabled: true, autoAppPatterns: ["unrelated"], autoOnFullscreen: false }
        ));
        verify(!Policy.shouldAutoActivate(
            { appId: "com.PigeonGames.Phigros", title: "Phigros", contentType: "game", fullscreen: false },
            { enabled: false, autoAppPatterns: ["unrelated"], autoOnFullscreen: false }
        ));

        // Service auto-activates on string contentType="game" and numeric ipc contentType=3.
        CompositorAdapter.focusToplevel("0x1");
        verify(!svc.autoActive);
        verify(!svc.suppressTouchGestures);

        CompositorAdapter.focusToplevel("0x4");
        verify(svc.autoActive);
        verify(svc.active);
        verify(svc.suppressTouchGestures);

        CompositorAdapter.focusToplevel("0x5");
        verify(svc.autoActive);
        verify(svc.active);
        verify(svc.suppressTouchGestures);

        CompositorAdapter.focusToplevel("0x1");
        verify(!svc.autoActive);
        verify(!svc.active);
        verify(!svc.suppressTouchGestures);
    }

    function test_suppress_touch_gestures_hard_blocks_edge_gestures() {
        // Default config has suppressTouchGestures: true.
        compare(Config.tablet.gameMode.suppressTouchGestures, true);
        verify(svc.suppressTouchGesturesConfig);

        // Policy hard-blocks without arming when suppressTouchGestures is true.
        var res1 = Policy.evaluateEdgeGesture(Policy.createState(), "dock:peek", 1000, 2500, {
            active: true,
            requireDoubleSwipe: true,
            suppressTouchGestures: true
        });
        verify(!res1.allow);
        verify(!res1.armed);
        verify(res1.blocked);
        compare(res1.state.armedAction, "");

        var res2 = Policy.evaluateEdgeGesture(res1.state, "dock:peek", 1200, 2500, {
            active: true,
            requireDoubleSwipe: true,
            suppressTouchGestures: true
        });
        verify(!res2.allow);
        verify(!res2.armed);
        verify(res2.blocked);

        // Service hard-blocks repeated edge gestures and never emits doubleSwipeArmed.
        CompositorAdapter.focusToplevel("0x4");
        verify(svc.active);
        verify(svc.suppressTouchGestures);
        armedSpy.clear();
        verify(!svc.checkEdgeGesture("dock:peek", 5000));
        verify(!svc.checkEdgeGesture("dock:peek", 5300));
        verify(!svc.checkEdgeGesture("home:show", 5600));
        verify(!svc.checkEdgeGesture("home:show", 5900));
        compare(armedSpy.count, 0);
    }
}
