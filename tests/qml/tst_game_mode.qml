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
        svc.isHomeVisible = false;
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

    function test_suppress_touch_gestures_hard_blocks_non_escape_and_allows_double_swipe_escape() {
        // Default config has suppressTouchGestures: true.
        compare(Config.tablet.gameMode.suppressTouchGestures, true);
        verify(svc.suppressTouchGesturesConfig);

        // Escape action classifier.
        verify(Policy.isGameEscapeAction("home:show"));
        verify(Policy.isGameEscapeAction("recents:toggle"));
        verify(!Policy.isGameEscapeAction("dock:peek"));
        verify(!Policy.isGameEscapeAction("bar:peek"));
        verify(!Policy.isGameEscapeAction("slideover:show"));
        verify(!Policy.isGameEscapeAction("panel:notifications"));
        verify(!Policy.isGameEscapeAction("panel:quick-settings"));

        // Policy hard-blocks all non-escape edge gestures without arming even on repeated swipes.
        var blockedActions = [
            "dock:peek",
            "bar:peek",
            "slideover:show",
            "panel:notifications",
            "panel:quick-settings",
            "corner-bl",
            "corner-br"
        ];
        for (var i = 0; i < blockedActions.length; i++) {
            var act = blockedActions[i];
            var r1 = Policy.evaluateEdgeGesture(Policy.createState(), act, 1000, 2500, {
                active: true,
                requireDoubleSwipe: true,
                suppressTouchGestures: true
            });
            verify(!r1.allow, act + " must not allow on 1st swipe");
            verify(!r1.armed, act + " must not arm on 1st swipe");
            verify(r1.blocked, act + " must be hard-blocked on 1st swipe");
            compare(r1.state.armedAction, "");

            var r2 = Policy.evaluateEdgeGesture(r1.state, act, 1200, 2500, {
                active: true,
                requireDoubleSwipe: true,
                suppressTouchGestures: true
            });
            verify(!r2.allow, act + " must not allow on 2nd swipe");
            verify(!r2.armed, act + " must not arm on 2nd swipe");
            verify(r2.blocked, act + " must remain hard-blocked on 2nd swipe");
        }

        // Policy allows double-swipe confirmation for escape actions (home:show, recents:toggle)
        // even when suppressTouchGestures is true.
        var escapeActions = ["home:show", "recents:toggle"];
        for (var j = 0; j < escapeActions.length; j++) {
            var esc = escapeActions[j];
            var e1 = Policy.evaluateEdgeGesture(Policy.createState(), esc, 2000, 2500, {
                active: true,
                requireDoubleSwipe: true,
                suppressTouchGestures: true
            });
            verify(!e1.allow, esc + " 1st swipe should arm, not immediately allow");
            verify(e1.armed, esc + " 1st swipe should arm");
            verify(!e1.blocked, esc + " 1st swipe should not hard-block");
            compare(e1.state.armedAction, esc);

            var e2 = Policy.evaluateEdgeGesture(e1.state, esc, 2500, 2500, {
                active: true,
                requireDoubleSwipe: true,
                suppressTouchGestures: true
            });
            verify(e2.allow, esc + " 2nd swipe within window should allow");
            verify(!e2.armed, esc + " 2nd swipe should disarm");
            compare(e2.state.armedAction, "");
        }

        // Service verifies both hard-block for non-escape actions and double-swipe escape
        // while Game Mode + suppressTouchGestures are active.
        CompositorAdapter.focusToplevel("0x4");
        verify(svc.active);
        verify(svc.suppressTouchGestures);
        armedSpy.clear();
        verify(!svc.checkEdgeGesture("dock:peek", 5000));
        verify(!svc.checkEdgeGesture("dock:peek", 5300));
        verify(!svc.checkEdgeGesture("bar:peek", 5400));
        verify(!svc.checkEdgeGesture("panel:notifications", 5500));
        verify(!svc.checkEdgeGesture("panel:quick-settings", 5600));
        compare(armedSpy.count, 0);

        verify(!svc.checkEdgeGesture("home:show", 6000));
        compare(armedSpy.count, 1);
        verify(svc.checkEdgeGesture("home:show", 6400));
        compare(armedSpy.count, 1);

        verify(!svc.checkEdgeGesture("recents:toggle", 7000));
        compare(armedSpy.count, 2);
        verify(svc.checkEdgeGesture("recents:toggle", 7500));
        compare(armedSpy.count, 2);
    }

    function test_isHomeVisible_clears_autoActive_even_with_game_toplevel() {
        // Focus a game window (Arcaea) -> autoActive & suppressTouchGestures engage.
        CompositorAdapter.focusToplevel("0x2");
        verify(svc.autoActive);
        verify(svc.active);
        verify(svc.suppressTouchGestures);

        // Returning to HomeScreen suppresses autoActive even if activeToplevel is stale.
        svc.isHomeVisible = true;
        verify(!svc.autoActive);
        verify(!svc.active);
        verify(!svc.suppressTouchGestures);

        // Same for contentType="game" window (Phigros).
        CompositorAdapter.focusToplevel("0x4");
        verify(!svc.autoActive);
        verify(!svc.active);
        verify(!svc.suppressTouchGestures);

        // Leaving HomeScreen restores autoActive for the focused game window.
        svc.isHomeVisible = false;
        verify(svc.autoActive);
        verify(svc.active);
        verify(svc.suppressTouchGestures);
    }
}
