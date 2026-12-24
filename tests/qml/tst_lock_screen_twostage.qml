import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/LockScreenModel.js" as LockScreenModel
import "../../shell/components"
import "../../shell/surfaces"

Item {
    id: root
    width: 1280
    height: 800

    QtObject {
        id: mockMpris
        property bool hasPlayer: true
        property bool isPlaying: false
        property string identity: "Spotify"
        property string trackTitle: "Nightfall"
        property string trackArtist: "Composer"
        property string trackAlbum: ""
        property string trackArtUrl: ""
        property int prevCount: 0
        property int toggleCount: 0
        property int nextCount: 0

        function previous() { prevCount += 1; }
        function togglePlaying() { toggleCount += 1; isPlaying = !isPlaying; }
        function next() { nextCount += 1; }
    }

    QtObject {
        id: mockNotifications
        property var history: [
            { id: 1, appName: "Mail", summary: "Hello", body: "Secret", isAndroid: false, timestampMs: 1700000000000 }
        ]
    }

    Item {
        id: surfaceHost
        width: 1280
        height: 800
    }

    LockScreen {
        id: lockScreen
        mprisService: mockMpris
        notificationService: mockNotifications
    }

    ClockHero {
        id: heroProbe
        liveClock: false
        timeText: "12:34"
        dateText: "12月20日 (日)"
    }

    TestCase {
        id: testCase
        name: "LockScreenTwoStage"
        when: windowShown

        property var activeSurface: null

        function _findByObjectName(item, name) {
            if (!item) return null;
            if (item.objectName === name) return item;
            const kids = item.children || [];
            for (let i = 0; i < kids.length; i++) {
                const found = _findByObjectName(kids[i], name);
                if (found) return found;
            }
            return null;
        }

        function _findInData(obj, name) {
            const list = (obj && obj.data) ? obj.data : [];
            for (let i = 0; i < list.length; i++) {
                if (list[i] && list[i].objectName === name) {
                    return list[i];
                }
            }
            return null;
        }

        function _createSurface(w, h) {
            if (activeSurface) {
                activeSurface.destroy();
                activeSurface = null;
            }
            surfaceHost.width = w;
            surfaceHost.height = h;
            root.width = w;
            root.height = h;
            const sl = _findInData(lockScreen, "sessionLock");
            verify(sl !== null && sl.surface !== null);
            activeSurface = sl.surface.createObject(surfaceHost, {
                width: w,
                height: h
            });
            verify(activeSurface !== null);
            wait(20);
            waitForItemPolished(activeSurface);
            return activeSurface;
        }

        function init() {
            Config.resetToDefaults();
            Config.loadConfigObject({
                profile: "tablet",
                theme: { reducedMotion: true },
                wallpaper: {
                    mode: "builtin",
                    path: "/tmp/attopad-wallpaper-test.png"
                }
            });
            Profile.hardwareInputAttached = false;
            mockMpris.hasPlayer = true;
            mockMpris.isPlaying = false;
            mockMpris.prevCount = 0;
            mockMpris.toggleCount = 0;
            mockMpris.nextCount = 0;
        }

        function cleanup() {
            if (activeSurface) {
                activeSurface.destroy();
                activeSurface = null;
            }
            if (lockScreen.locked) {
                lockScreen.unlock();
            }
            root.width = 1280;
            root.height = 800;
            surfaceHost.width = 1280;
            surfaceHost.height = 800;
        }

        function test_stage_model_transitions_and_constants() {
            compare(LockScreenModel.AUTH_IDLE_RETURN_MS, 20000);
            compare(LockScreenModel.UNLOCK_SWIPE_MIN_PX, 48);

            compare(LockScreenModel.initialStage(true, true), "cover");
            compare(LockScreenModel.initialStage(true, undefined), "cover");
            compare(LockScreenModel.initialStage(true, false), "auth");
            compare(LockScreenModel.initialStage(false, true), "auth");
            compare(LockScreenModel.initialStage(false, false), "auth");

            compare(LockScreenModel.nextStageOnEvent("cover", "swipe-up", true, true), "auth");
            compare(LockScreenModel.nextStageOnEvent("cover", "tap", true, true), "auth");
            compare(LockScreenModel.nextStageOnEvent("cover", "keypress", true, true), "auth");
            compare(LockScreenModel.nextStageOnEvent("cover", "unknown", true, true), "cover");

            compare(LockScreenModel.nextStageOnEvent("auth", "cancel", true, true), "cover");
            compare(LockScreenModel.nextStageOnEvent("auth", "swipe-down", true, true), "cover");
            compare(LockScreenModel.nextStageOnEvent("auth", "auth-timeout", true, true), "cover");
            compare(LockScreenModel.nextStageOnEvent("auth", "lock", true, true), "cover");
            compare(LockScreenModel.nextStageOnEvent("auth", "unknown", true, true), "auth");

            // Disabled two-stage or non-tablet always stays in auth.
            compare(LockScreenModel.nextStageOnEvent("cover", "lock", true, false), "auth");
            compare(LockScreenModel.nextStageOnEvent("auth", "cancel", true, false), "auth");
            compare(LockScreenModel.nextStageOnEvent("cover", "lock", false, true), "auth");
            compare(LockScreenModel.nextStageOnEvent("auth", "auth-timeout", false, true), "auth");

            // Notification summary gracefully handles null/empty/valid inputs.
            const emptyRes = LockScreenModel.summarizeNotifications(null, {});
            compare(emptyRes.totalCount, 0);
            compare(emptyRes.items.length, 0);
        }

        function test_clock_hero_date_above_option() {
            const timeItem = _findByObjectName(heroProbe, "clockTime");
            const dateAboveItem = _findByObjectName(heroProbe, "clockDateAbove");
            const dateBelowItem = _findByObjectName(heroProbe, "clockDateBelow");
            const ruleAbove = _findByObjectName(heroProbe, "clockRuleAbove");
            const ruleBelow = _findByObjectName(heroProbe, "clockRuleBelow");
            verify(timeItem !== null && dateAboveItem !== null && dateBelowItem !== null);
            verify(ruleAbove !== null && ruleBelow !== null);
            compare(timeItem.font.family, Theme.fontMono);
            compare(timeItem.color, Theme.chalkText);
            compare(dateAboveItem.color, Theme.flintTextMuted);
            compare(ruleAbove.height, Theme.borderWidth);

            heroProbe.dateAbove = false;
            wait(10);
            waitForItemPolished(heroProbe);
            compare(dateAboveItem.visible, false);
            compare(ruleAbove.visible, false);
            compare(dateBelowItem.visible, true);
            compare(ruleBelow.visible, true);
            verify(dateBelowItem.y > timeItem.y);

            heroProbe.dateAbove = true;
            wait(10);
            waitForItemPolished(heroProbe);
            compare(dateAboveItem.visible, true);
            compare(ruleAbove.visible, true);
            compare(dateBelowItem.visible, false);
            compare(ruleBelow.visible, false);
            verify(dateAboveItem.y < timeItem.y);
        }

        function test_default_two_stage_cover_wallpaper_and_desktop_fallback() {
            compare(Config.lockScreen.twoStage, true);
            compare(lockScreen.twoStageEnabled, true);
            compare(lockScreen.useBlurredDesktop, false);
            compare(lockScreen.useWallpaperBackdrop, true);

            lockScreen.lock();
            compare(lockScreen.stage, "cover");

            const surf = _createSurface(1600, 1068);
            const wallImg = _findByObjectName(surf, "lockWallpaperImage");
            const wallScrim = _findByObjectName(surf, "lockWallpaperScrim");
            const cover = _findByObjectName(surf, "lockCoverStage");
            const hero = _findByObjectName(surf, "lockCoverClockHero");
            const hint = _findByObjectName(surf, "lockSwipeHintLabel");
            const coverMedia = _findByObjectName(surf, "lockCoverMediaCard");
            const coverNotif = _findByObjectName(surf, "lockCoverNotifCard");
            const playBtn = _findByObjectName(surf, "lockCoverMediaPlayPause");
            const cancelBtn = _findByObjectName(surf, "lockCancelBtn");

            verify(wallImg !== null && wallScrim !== null);
            compare(String(wallImg.source), "file:///tmp/attopad-wallpaper-test.png");
            compare(wallScrim.visible, true);
            compare(wallScrim.color.toString(), "#c70c0e10");
            const homePill = _findByObjectName(surf, "lockCoverHomePill");
            verify(homePill !== null);
            compare(homePill.radius, 0);
            verify(cover !== null && cover.visible);
            verify(hero !== null && hero.dateAbove === true);
            verify(hint !== null && hint.text === "Swipe up to unlock");
            Config.setStateValue("shell.locale", "ja");
            compare(hint.text, "上にスワイプしてロック解除");
            Config.setStateValue("shell.locale", "en");
            compare(hint.text, "Swipe up to unlock");
            verify(coverMedia !== null && coverMedia.visible);
            verify(coverNotif !== null && coverNotif.visible);
            verify(cancelBtn !== null && !cancelBtn.visible);

            // Media controls work directly on cover without switching to auth.
            mouseClick(playBtn);
            compare(mockMpris.toggleCount, 1);
            compare(lockScreen.stage, "cover");

            // Desktop profile bypasses 2-stage cover.
            Config.loadConfigObject({ profile: "desktop" });
            compare(lockScreen.twoStageEnabled, false);
            compare(lockScreen.stage, "auth");
        }

        function test_tap_swipe_cancel_idle_and_power_menu_from_cover() {
            lockScreen.lock();
            const surf = _createSurface(1280, 800);
            const cover = _findByObjectName(surf, "lockCoverStage");
            const cancelBtn = _findByObjectName(surf, "lockCancelBtn");
            const idleTimer = _findInData(lockScreen, "lockAuthIdleTimer");
            verify(cover !== null && cancelBtn !== null && idleTimer !== null);
            compare(idleTimer.interval, 20000);
            compare(idleTimer.running, false);

            // Short upward drag stays on cover.
            mouseDrag(cover, 120, 400, 0, -20, Qt.LeftButton, Qt.NoModifier, 40);
            wait(20);
            compare(lockScreen.stage, "cover");

            // Upward drag >= 48px switches to auth and starts idle timer.
            mouseDrag(cover, 120, 400, 0, -90, Qt.LeftButton, Qt.NoModifier, 40);
            wait(20);
            compare(lockScreen.stage, "auth");
            compare(idleTimer.running, true);
            compare(cancelBtn.visible, true);

            // Cancel button returns to cover and stops idle timer.
            mouseClick(cancelBtn);
            wait(20);
            compare(lockScreen.stage, "cover");
            compare(idleTimer.running, false);

            // Tap on cover empty area reveals auth.
            mouseClick(cover, 120, 400);
            wait(20);
            compare(lockScreen.stage, "auth");

            // Downward drag >= 48px on auth returns to cover.
            mouseDrag(surf, 120, 200, 0, 90, Qt.LeftButton, Qt.NoModifier, 40);
            wait(20);
            compare(lockScreen.stage, "cover");

            // Idle timeout event returns auth to cover.
            lockScreen.revealAuth();
            compare(lockScreen.stage, "auth");
            lockScreen.handleStageEvent("auth-timeout");
            compare(lockScreen.stage, "cover");

            // Power menu opens cleanly even on cover stage.
            const powerOverlay = _findByObjectName(surf, "lockPowerMenuOverlay");
            verify(powerOverlay !== null);
            lockScreen.togglePowerMenu();
            wait(20);
            compare(lockScreen.powerMenuOpen, true);
            compare(powerOverlay.visible, true);
            lockScreen.closePowerMenu();
            compare(powerOverlay.visible, false);
        }

        function _readRelativeFile(path) {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl(path), false);
            xhr.send();
            return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
        }

        function _findObjectRecursive(obj, name, visited) {
            if (!obj) return null;
            const seen = visited || [];
            if (seen.indexOf(obj) >= 0) return null;
            seen.push(obj);
            if (obj.objectName === name) return obj;
            const lists = [obj.children, obj.data, obj.resources];
            for (let l = 0; l < lists.length; l++) {
                const list = lists[l];
                if (!list || typeof list.length !== "number") continue;
                for (let i = 0; i < list.length; i++) {
                    const found = _findObjectRecursive(list[i], name, seen);
                    if (found) return found;
                }
            }
            return null;
        }

        function test_keypress_on_cover_forwards_first_digit_and_escape_returns() {
            lockScreen.lock();
            const surf = _createSurface(1280, 800);
            const lockRoot = _findByObjectName(surf, "lockRootItem");
            const keypad = _findByObjectName(surf, "lockPinKeypad");
            verify(lockRoot !== null && keypad !== null);
            lockRoot.forceActiveFocus();
            wait(10);
            compare(lockScreen.stage, "cover");

            // Bare modifier does not leave cover.
            keyClick(Qt.Key_Shift);
            compare(lockScreen.stage, "cover");

            // First digit jumps straight to auth AND preserves '5'.
            keyClick(Qt.Key_5);
            wait(20);
            compare(lockScreen.stage, "auth");
            compare(keypad.inputText, "5");

            // Escape on auth returns cleanly to cover.
            keyClick(Qt.Key_Escape);
            wait(20);
            compare(lockScreen.stage, "cover");
        }

        function test_auth_stage_power_actions_invoke_systemctl() {
            const powerSrc = _readRelativeFile("../../shell/components/PowerActions.qml");
            verify(powerSrc.length > 0);
            verify(powerSrc.indexOf("loginctl") < 0, "PowerActions.qml must not reference loginctl");

            lockScreen.lock();
            compare(lockScreen.twoStageEnabled, true);
            lockScreen.revealAuth();
            compare(lockScreen.stage, "auth");
            compare(lockScreen.powerMenuOpen, false);

            const surf = _createSurface(1280, 800);
            const dragHandler = _findObjectRecursive(surf, "lockAuthDragHandler");
            verify(dragHandler !== null && dragHandler.parent && dragHandler.parent.enabled === true && dragHandler.parent.z === 1);

            const powerRow = _findObjectRecursive(surf, "powerActionsRow");
            verify(powerRow !== null && powerRow.visible === true);
            const powerProc = _findObjectRecursive(powerRow, "powerActionProc");
            verify(powerProc !== null);

            const suspendSpy = createTemporaryObject(signalSpyComponent, testCase, { target: powerRow, signalName: "suspendRequested" });
            const rebootSpy = createTemporaryObject(signalSpyComponent, testCase, { target: powerRow, signalName: "rebootRequested" });
            const poweroffSpy = createTemporaryObject(signalSpyComponent, testCase, { target: powerRow, signalName: "poweroffRequested" });
            const runningSpy = createTemporaryObject(signalSpyComponent, testCase, { target: powerProc, signalName: "runningChanged" });
            verify(suspendSpy !== null && rebootSpy !== null && poweroffSpy !== null && runningSpy !== null);

            const cases = [
                { name: "powerBtn_suspend", verb: "suspend", spy: suspendSpy, expectedRunningChanges: 1 },
                { name: "powerBtn_reboot", verb: "reboot", spy: rebootSpy, expectedRunningChanges: 3 },
                { name: "powerBtn_poweroff", verb: "poweroff", spy: poweroffSpy, expectedRunningChanges: 5 }
            ];

            const pendingOverlay = _findObjectRecursive(surf, "lockPendingPowerOverlay");
            const pendingLabel = _findObjectRecursive(surf, "lockPendingPowerLabel");
            verify(pendingOverlay !== null && pendingLabel !== null);
            compare(pendingOverlay.visible, false);

            for (let i = 0; i < cases.length; i++) {
                const c = cases[i];
                const btn = _findObjectRecursive(powerRow, c.name);
                verify(btn !== null, "Missing " + c.name);
                compare(btn.visible, true);
                verify(btn.width >= 48, c.name + " width must be >= 48 on tablet, got " + btn.width);
                verify(btn.height >= 48, c.name + " height must be >= 48 on tablet, got " + btn.height);

                if (c.verb === "suspend") {
                    mouseClick(btn);
                    wait(10);
                    compare(c.spy.count, 1);
                } else {
                    // Destructive actions require 2-tap confirmation within 3s.
                    mouseClick(btn);
                    wait(10);
                    compare(powerRow.confirmAction, c.verb);
                    compare(c.spy.count, 0);
                    mouseClick(btn);
                    wait(10);
                    compare(c.spy.count, 1);
                    compare(powerRow.confirmAction, "");
                }
                compare(powerProc.command, ["systemctl", c.verb]);
                compare(powerProc.running, true);
                compare(runningSpy.count, c.expectedRunningChanges);
                if (c.verb === "reboot") {
                    compare(lockScreen.locked, true);
                    compare(lockScreen.pendingPowerAction, "reboot");
                    compare(pendingOverlay.visible, true);
                    compare(pendingLabel.text, "Rebooting…");
                } else if (c.verb === "poweroff") {
                    // Existing pendingPowerAction stays locked on "reboot" against duplicate/conflicting transition.
                    compare(lockScreen.locked, true);
                    compare(lockScreen.pendingPowerAction, "reboot");
                    compare(pendingOverlay.visible, true);
                }
            }
        }
    }

    Component {
        id: signalSpyComponent
        SignalSpy {}
    }
}
