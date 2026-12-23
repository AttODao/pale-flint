import QtQuick
import QtTest
import "../../shell/core"

Item {
    id: root
    width: 200
    height: 200

    IpcRouter {
        id: router
    }

    SignalSpy { id: audioSpy; target: router; signalName: "audioActionRequested" }
    SignalSpy { id: switcherSpy; target: router; signalName: "switcherActionRequested" }
    SignalSpy { id: windowActionSpy; target: router; signalName: "windowActionRequested" }
    SignalSpy { id: splitRatioSpy; target: router; signalName: "windowSplitRatioRequested" }
    SignalSpy { id: snapCornerSpy; target: router; signalName: "windowSnapCornerRequested" }
    SignalSpy { id: gameModeSpy; target: router; signalName: "tabletGameModeRequested" }
    SignalSpy { id: extraDimSpy; target: router; signalName: "displayExtraDimRequested" }
    SignalSpy { id: chargeLimitSpy; target: router; signalName: "powerChargeLimitRequested" }
    SignalSpy { id: screenshotSpy; target: router; signalName: "screenshotActionRequested" }
    SignalSpy { id: themeSpy; target: router; signalName: "themeActionRequested" }
    SignalSpy { id: profileSpy; target: router; signalName: "profileSetRequested" }
    SignalSpy { id: tabletModeSpy; target: router; signalName: "tabletModeRequested" }
    SignalSpy { id: panelToggleSpy; target: router; signalName: "panelToggleRequested" }
    SignalSpy { id: panelOpenSpy; target: router; signalName: "panelOpenRequested" }
    SignalSpy { id: settingsActionSpy; target: router; signalName: "settingsActionRequested" }
    SignalSpy { id: sessionActionSpy; target: router; signalName: "sessionActionRequested" }
    SignalSpy { id: noteSpy; target: router; signalName: "noteActionRequested" }
    SignalSpy { id: navSpy; target: router; signalName: "navActionRequested" }
    SignalSpy { id: gestureSpy; target: router; signalName: "gestureActionRequested" }
    SignalSpy { id: slideOverSpy; target: router; signalName: "slideOverActionRequested" }
    SignalSpy { id: lockPeekSpy; target: router; signalName: "lockPeekRequested" }
    SignalSpy { id: userWakeSpy; target: router; signalName: "userWakeRequested" }

    TestCase {
        name: "IpcRouterDispatchTests"

        property bool observedSkipGuard: false

        function init() {
            Config.resetToDefaults();
            Profile.hardwareInputAttached = false;
            Theme.setMode("dark");
            audioSpy.clear();
            switcherSpy.clear();
            windowActionSpy.clear();
            splitRatioSpy.clear();
            snapCornerSpy.clear();
            gameModeSpy.clear();
            extraDimSpy.clear();
            chargeLimitSpy.clear();
            screenshotSpy.clear();
            themeSpy.clear();
            profileSpy.clear();
            tabletModeSpy.clear();
            panelToggleSpy.clear();
            panelOpenSpy.clear();
            settingsActionSpy.clear();
            sessionActionSpy.clear();
            noteSpy.clear();
            navSpy.clear();
            gestureSpy.clear();
            slideOverSpy.clear();
            lockPeekSpy.clear();
            userWakeSpy.clear();
            observedSkipGuard = false;
        }

        function test_kebabAndCamelNormalizationParity() {
            verify(router.dispatch("audio", "mic-mute", []));
            verify(router.dispatch("audio", "micMute", []));
            compare(audioSpy.count, 2);
            compare(audioSpy.signalArguments[0][0], "mic-mute");
            compare(audioSpy.signalArguments[1][0], "mic-mute");

            verify(router.dispatch("switcher", "mru-next", []));
            verify(router.dispatch("switcher", "mruNext", []));
            verify(router.dispatch("switcher", "mru-prev", []));
            verify(router.dispatch("switcher", "mruPrev", []));
            compare(switcherSpy.count, 4);
            compare(switcherSpy.signalArguments[0][0], "mru-next");
            compare(switcherSpy.signalArguments[1][0], "mru-next");
            compare(switcherSpy.signalArguments[2][0], "mru-prev");
            compare(switcherSpy.signalArguments[3][0], "mru-prev");

            verify(router.dispatch("window", "split-ratio", ["0.65"]));
            verify(router.dispatch("window", "splitRatio", []));
            compare(splitRatioSpy.count, 2);
            compare(splitRatioSpy.signalArguments[0][0], "0.65");
            compare(splitRatioSpy.signalArguments[1][0], "cycle");

            verify(router.dispatch("window", "split-swap", []));
            verify(router.dispatch("window", "splitSwap", []));
            compare(windowActionSpy.count, 2);
            compare(windowActionSpy.signalArguments[0][0], "split-swap");
            compare(windowActionSpy.signalArguments[1][0], "split-swap");

            verify(router.dispatch("window", "snap-corner", ["tl"]));
            verify(router.dispatch("window", "snapCorner", []));
            compare(snapCornerSpy.count, 2);
            compare(snapCornerSpy.signalArguments[0][0], "tl");
            compare(snapCornerSpy.signalArguments[1][0], "next");

            verify(router.dispatch("tablet", "game-mode", ["on"]));
            verify(router.dispatch("tablet", "gameMode", []));
            compare(gameModeSpy.count, 2);
            compare(gameModeSpy.signalArguments[0][0], "on");
            compare(gameModeSpy.signalArguments[1][0], "toggle");

            verify(router.dispatch("display", "extra-dim", ["set", "0.4"]));
            verify(router.dispatch("display", "extraDim", ["off"]));
            compare(extraDimSpy.count, 2);
            compare(extraDimSpy.signalArguments[0][0], "set");
            compare(extraDimSpy.signalArguments[0][1], "0.4");
            compare(extraDimSpy.signalArguments[1][0], "off");
            compare(extraDimSpy.signalArguments[1][1], "");

            verify(router.dispatch("power", "charge-limit", ["set", "80"]));
            verify(router.dispatch("power", "chargeLimit", []));
            compare(chargeLimitSpy.count, 2);
            compare(chargeLimitSpy.signalArguments[0][0], "set");
            compare(chargeLimitSpy.signalArguments[0][1], "80");
            compare(chargeLimitSpy.signalArguments[1][0], "toggle");
            compare(chargeLimitSpy.signalArguments[1][1], "");

            verify(router.dispatch("screenshot", "preview-dismiss", []));
            verify(router.dispatch("screenshot", "previewDismiss", []));
            compare(screenshotSpy.count, 2);
            compare(screenshotSpy.signalArguments[0][0], "preview-dismiss");
            compare(screenshotSpy.signalArguments[1][0], "preview-dismiss");

            verify(router.dispatch("note", "append", ["hello", "world"]));
            compare(noteSpy.count, 1);
            compare(noteSpy.signalArguments[0][0], "append");
            compare(noteSpy.signalArguments[0][1], "hello world");

            verify(router.dispatch("session", "lock", []));
            verify(router.dispatch("session", "logout", []));
            verify(router.dispatch("session", "menu", []));
            verify(router.dispatch("session", "other", []));
            router.sessionLogout();
            compare(sessionActionSpy.count, 4);
            compare(sessionActionSpy.signalArguments[0][0], "lock");
            compare(sessionActionSpy.signalArguments[1][0], "logout");
            compare(sessionActionSpy.signalArguments[2][0], "menu");
            compare(sessionActionSpy.signalArguments[3][0], "logout");
            compare(panelToggleSpy.count, 1);
            compare(panelToggleSpy.signalArguments[0][0], "session");

            verify(router.dispatch("nav", "back", []));
            compare(navSpy.count, 1);
            compare(navSpy.signalArguments[0][0], "back");

            verify(router.dispatch("lock", "peek", []));
            verify(router.dispatch("lock", "peek", ["8"]));
            compare(lockPeekSpy.count, 2);
            compare(lockPeekSpy.signalArguments[0][0], 0);
            compare(lockPeekSpy.signalArguments[1][0], 8);

            verify(router.dispatch("sleep", "user-wake", []));
            verify(router.dispatch("sleep", "userWake", []));
            compare(userWakeSpy.count, 2);

            verify(router.dispatch("gesture", "swipe-h", ["next"]));
            verify(router.dispatch("gesture", "swipeH", ["prev"]));
            verify(router.dispatch("gesture", "home-3f", []));
            verify(router.dispatch("gesture", "home3f", []));
            compare(gestureSpy.count, 4);
            compare(gestureSpy.signalArguments[0][0], "swipe-h");
            compare(gestureSpy.signalArguments[0][1], "next");
            compare(gestureSpy.signalArguments[1][0], "swipe-h");
            compare(gestureSpy.signalArguments[1][1], "prev");
            compare(gestureSpy.signalArguments[2][0], "home-3f");
            compare(gestureSpy.signalArguments[3][0], "home-3f");
            compare(router.dispatch("gesture", "unknown", []), false);

            verify(router.dispatch("slideover", "edge-swipe", ["right"]));
            verify(router.dispatch("slideover", "edgeSwipe", ["left"]));
            compare(slideOverSpy.count, 2);
            compare(slideOverSpy.signalArguments[0][0], "edge-swipe");
            compare(slideOverSpy.signalArguments[0][1], "right");
            compare(slideOverSpy.signalArguments[1][0], "edge-swipe");
            compare(slideOverSpy.signalArguments[1][1], "left");

            compare(router.dispatch("nonexistent", "noop", []), false);
            compare(router.dispatch("power", "unknown", []), false);
            compare(router.dispatch("lock", "unknown", []), false);
            compare(router.dispatch("sleep", "unknown", []), false);
        }

        function test_settingsTargetAndPanelAlias() {
            verify(router.dispatch("settings", "open", []));
            verify(router.dispatch("settings", "open", ["network"]));
            verify(router.dispatch("settings", "toggle", []));
            verify(router.dispatch("settings", "toggle", ["appearance"]));
            verify(router.dispatch("settings", "close", []));
            compare(settingsActionSpy.count, 5);
            compare(settingsActionSpy.signalArguments[0][0], "open");
            compare(settingsActionSpy.signalArguments[0][1], "");
            compare(settingsActionSpy.signalArguments[1][0], "open");
            compare(settingsActionSpy.signalArguments[1][1], "network");
            compare(settingsActionSpy.signalArguments[2][0], "toggle");
            compare(settingsActionSpy.signalArguments[2][1], "");
            compare(settingsActionSpy.signalArguments[3][0], "toggle");
            compare(settingsActionSpy.signalArguments[3][1], "appearance");
            compare(settingsActionSpy.signalArguments[4][0], "close");
            compare(settingsActionSpy.signalArguments[4][1], "");

            compare(router.dispatch("settings", "invalid", []), false);

            router.settingsOpen("display");
            router.settingsToggle("audio");
            router.settingsClose();
            compare(settingsActionSpy.count, 8);
            compare(settingsActionSpy.signalArguments[5][0], "open");
            compare(settingsActionSpy.signalArguments[5][1], "display");
            compare(settingsActionSpy.signalArguments[6][0], "toggle");
            compare(settingsActionSpy.signalArguments[6][1], "audio");
            compare(settingsActionSpy.signalArguments[7][0], "close");

            verify(router.dispatch("panel", "open", ["settings"]));
            verify(router.dispatch("panel", "open", ["settings", "audio"]));
            compare(panelOpenSpy.count, 2);
            compare(panelOpenSpy.signalArguments[0][0], "settings");
            compare(panelOpenSpy.signalArguments[0][1], "");
            compare(panelOpenSpy.signalArguments[1][0], "settings");
            compare(panelOpenSpy.signalArguments[1][1], "audio");
        }

        function test_singleSourceSideEffectsAndSkipGuardOpt() {
            // Default architectural-mineral preset is dark-only.
            verify(router.dispatch("theme", "light", []));
            compare(Theme.mode, "dark");
            compare(themeSpy.count, 1);
            compare(themeSpy.signalArguments[0][0], "dark");

            // Legacy dual-mode preset still switches light/dark via IPC.
            Config.loadConfigObject({ theme: { preset: "monochrome", mode: "dark" } });
            verify(router.dispatch("theme", "light", []));
            compare(Theme.mode, "light");
            compare(themeSpy.count, 2);
            compare(themeSpy.signalArguments[1][0], "light");

            verify(router.dispatch("theme", "toggle", []));
            compare(Theme.mode, "dark");

            verify(router.dispatch("profile", "set", ["tablet"]));
            compare(Profile.convergenceOverride, "tablet");
            compare(profileSpy.count, 1);
            compare(profileSpy.signalArguments[0][0], "tablet");

            Config.loadConfigObject({ profile: "tablet" });
            verify(router.dispatch("tablet", "mode", ["windowed"]));
            compare(Profile.tabletDisplayMode, "windowed");
            compare(tabletModeSpy.count, 1);
            compare(tabletModeSpy.signalArguments[0][0], "windowed");

            var handler = function(_name) {
                observedSkipGuard = router.skipGameModeGuard;
            };
            router.panelToggleRequested.connect(handler);
            compare(router.skipGameModeGuard, false);
            verify(router.dispatch("panel", "toggle", ["notifications"], { skipGameModeGuard: true }));
            compare(observedSkipGuard, true);
            compare(router.skipGameModeGuard, false);
            router.panelToggleRequested.disconnect(handler);
        }

        function test_ipcHandlerTargetsPreserved() {
            const expected = [
                "panel", "launcher", "dock", "bar", "home", "nav", "session",
                "monitors", "audio", "brightness", "media", "recorder",
                "screenshot", "switcher", "osk", "profile", "theme",
                "window", "tablet", "workspace", "gesture", "slideover", "note",
                "display", "power", "lock", "sleep"
            ];
            const found = {};
            const kids = router.data;
            for (let i = 0; i < kids.length; i++) {
                if (kids[i] && kids[i].target) {
                    found[String(kids[i].target)] = true;
                }
            }
            for (let j = 0; j < expected.length; j++) {
                verify(found[expected[j]] === true, "Missing IpcHandler target: " + expected[j]);
            }
        }
    }
}
