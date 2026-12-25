import QtQuick
import QtTest
import "../../shell/core"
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
        property var trackTitle: "Track"
        property var trackArtist: "Artist"
        property var trackAlbum: ""
        property var trackArtUrl: ""
        property int prevCount: 0
        property int toggleCount: 0
        property int nextCount: 0

        function previous() { prevCount += 1; }
        function togglePlaying() { toggleCount += 1; isPlaying = !isPlaying; }
        function next() { nextCount += 1; }
    }

    Item {
        id: surfaceHost
        width: 1280
        height: 800
    }

    LockScreen {
        id: lockScreen
        mprisService: mockMpris
    }

    SignalSpy {
        id: engagedSpy
        target: lockScreen
        signalName: "lockEngaged"
    }

    SignalSpy {
        id: releasedSpy
        target: lockScreen
        signalName: "lockReleased"
    }

    SignalSpy {
        id: userInteractedSpy
        target: lockScreen
        signalName: "userInteracted"
    }

    TestCase {
        name: "LockScreenUnlock"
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

        function _findSessionLock() {
            const list = lockScreen.data || [];
            for (let i = 0; i < list.length; i++) {
                if (list[i] && list[i].objectName === "sessionLock") {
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
            const sl = _findSessionLock();
            verify(sl !== null, "Expected sessionLock object");
            verify(sl.surface !== null, "Expected sessionLock.surface Component");
            activeSurface = sl.surface.createObject(surfaceHost, {
                width: w,
                height: h
            });
            verify(activeSurface !== null, "Failed to instantiate lock surface");
            wait(20);
            waitForItemPolished(activeSurface);
            return activeSurface;
        }

        function _rectsOverlap(a, b) {
            const pa = a.mapToItem(surfaceHost, 0, 0);
            const pb = b.mapToItem(surfaceHost, 0, 0);
            const ax2 = pa.x + a.width;
            const ay2 = pa.y + a.height;
            const bx2 = pb.x + b.width;
            const by2 = pb.y + b.height;
            return pa.x < bx2 && ax2 > pb.x && pa.y < by2 && ay2 > pb.y;
        }

        function init() {
            Config.resetToDefaults();
            Config.loadConfigObject({
                profile: "tablet",
                lockScreen: { twoStage: false, user: "alice", enablePinPad: true, autoSubmitPin: true }
            });
            Profile.hardwareInputAttached = false;
            mockMpris.hasPlayer = true;
            mockMpris.isPlaying = false;
            mockMpris.identity = "Spotify";
            mockMpris.trackTitle = "Track";
            mockMpris.trackArtist = "Artist";
            mockMpris.trackAlbum = "";
            mockMpris.trackArtUrl = "";
            mockMpris.prevCount = 0;
            mockMpris.toggleCount = 0;
            mockMpris.nextCount = 0;
            engagedSpy.clear();
            releasedSpy.clear();
            userInteractedSpy.clear();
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

        function test_lock_and_unlock_emits_signals_cleanly() {
            compare(lockScreen.locked, false);

            lockScreen.lock();
            compare(lockScreen.locked, true);
            compare(engagedSpy.count, 1);

            // Must unlock declaratively via locked = false without throwing TypeError
            // on non-existent WlSessionLock.unlock().
            lockScreen.unlock();
            compare(lockScreen.locked, false);
            compare(releasedSpy.count, 1);

            // Unlocking again when already unlocked is a clean no-op.
            lockScreen.unlock();
            compare(lockScreen.locked, false);
            compare(releasedSpy.count, 1);
        }

        function test_pam_unlocked_signal_releases_lock_and_emits_user_interacted() {
            let pamAuth = null;
            for (let i = 0; i < lockScreen.data.length; i++) {
                const obj = lockScreen.data[i];
                if (obj && obj.authState !== undefined && typeof obj.unlocked === "function") {
                    pamAuth = obj;
                    break;
                }
            }
            verify(pamAuth !== null, "Expected PamAuthService instance on LockScreen");

            lockScreen.lock();
            compare(lockScreen.locked, true);
            lockScreen.powerMenuOpen = true;
            lockScreen.pendingPowerAction = "reboot";
            releasedSpy.clear();
            userInteractedSpy.clear();

            pamAuth.unlocked();
            compare(lockScreen.locked, false);
            compare(lockScreen.powerMenuOpen, false);
            compare(lockScreen.pendingPowerAction, "");
            compare(userInteractedSpy.count, 1);
            compare(releasedSpy.count, 1);

            // Re-emitting unlocked() after release must not re-fire signals.
            pamAuth.unlocked();
            compare(userInteractedSpy.count, 1);
            compare(releasedSpy.count, 1);
        }

        function test_media_card_layout_and_touch_landscape_and_portrait() {
            verify(lockScreen.hasMediaCard, "Expected hasMediaCard to be true");
            lockScreen.lock();

            // Landscape 1280x800: side-by-side 2-column grid
            const surfLand = _createSurface(1280, 800);
            const gridL = _findByObjectName(surfLand, "lockMainGrid");
            const authL = _findByObjectName(surfLand, "lockAuthCard");
            const mediaL = _findByObjectName(surfLand, "lockMediaCard");
            const keypadL = _findByObjectName(surfLand, "lockPinKeypad");
            const key1L = _findByObjectName(surfLand, "pinKey_1");
            const key2L = _findByObjectName(surfLand, "pinKey_2");
            const prevL = _findByObjectName(surfLand, "lockMediaPrev");
            const playL = _findByObjectName(surfLand, "lockMediaPlayPause");
            const nextL = _findByObjectName(surfLand, "lockMediaNext");

            verify(gridL !== null && authL !== null && mediaL !== null && keypadL !== null);
            verify(key1L !== null && key2L !== null && prevL !== null && playL !== null && nextL !== null);
            compare(gridL.columns, 2);
            verify(authL.width > 0 && authL.height > 0);
            verify(mediaL.width > 0 && mediaL.height > 0);
            verify(!_rectsOverlap(authL, mediaL), "Auth card and media card overlap in landscape");

            mouseClick(key1L);
            mouseClick(key2L);
            compare(keypadL.inputText, "12");

            mouseClick(prevL);
            mouseClick(playL);
            mouseClick(nextL);
            compare(mockMpris.prevCount, 1);
            compare(mockMpris.toggleCount, 1);
            compare(mockMpris.nextCount, 1);

            // Narrow portrait 720x1280: stacked 1-column grid, companion hidden during auth (< 900px) to prevent vertical overflow.
            const surfPort = _createSurface(720, 1280);
            const gridP = _findByObjectName(surfPort, "lockMainGrid");
            const authP = _findByObjectName(surfPort, "lockAuthCard");
            const companionP = _findByObjectName(surfPort, "lockCompanionColumn");
            verify(gridP !== null && authP !== null && companionP !== null);
            compare(gridP.columns, 1);
            verify(authP.width > 0 && authP.height > 0);
            compare(companionP.visible, false);
        }

        function test_media_card_handles_null_fields_and_stays_interactive() {
            mockMpris.trackArtUrl = null;
            mockMpris.trackTitle = undefined;
            mockMpris.trackArtist = null;
            mockMpris.trackAlbum = undefined;
            lockScreen.lock();

            const surf = _createSurface(1280, 800);
            const media = _findByObjectName(surf, "lockMediaCard");
            const playBtn = _findByObjectName(surf, "lockMediaPlayPause");
            verify(media !== null && playBtn !== null);
            verify(media.height > 0);

            mouseClick(playBtn);
            compare(mockMpris.toggleCount, 1);
        }

        function test_power_menu_modal_toggle_dismiss_and_actions() {
            compare(lockScreen.powerMenuOpen, false);

            // Toggle while unlocked must stay closed.
            lockScreen.togglePowerMenu();
            compare(lockScreen.powerMenuOpen, false);

            lockScreen.lock();
            compare(lockScreen.powerMenuOpen, false);
            const surf = _createSurface(1280, 800);
            const overlay = _findByObjectName(surf, "lockPowerMenuOverlay");
            const scrim = _findByObjectName(surf, "lockPowerMenuScrim");
            const card = _findByObjectName(surf, "lockPowerMenuCard");
            const suspendBtn = _findByObjectName(surf, "lockPowerSuspendBtn");
            const rebootBtn = _findByObjectName(surf, "lockPowerRebootBtn");
            const poweroffBtn = _findByObjectName(surf, "lockPowerPoweroffBtn");
            let powerProc = null;
            for (let p = 0; p < lockScreen.data.length; p++) {
                if (lockScreen.data[p] && lockScreen.data[p].objectName === "lockPowerProc") {
                    powerProc = lockScreen.data[p];
                    break;
                }
            }
            verify(overlay !== null && scrim !== null && card !== null);
            verify(suspendBtn !== null && rebootBtn !== null && poweroffBtn !== null);
            verify(powerProc !== null);
            compare(card.radius, Theme.chamferLg);
            compare(poweroffBtn.variant, "danger");
            const authCard = _findByObjectName(surf, "lockAuthCard");
            verify(authCard !== null);
            compare(authCard.radius, Theme.chamferLg);
            compare(authCard.color, Theme.flintBase);

            compare(overlay.visible, false);
            lockScreen.togglePowerMenu();
            wait(20);
            compare(lockScreen.powerMenuOpen, true);
            compare(overlay.visible, true);

            // Tapping scrim dismisses power menu.
            mouseClick(scrim, 10, 10);
            compare(lockScreen.powerMenuOpen, false);
            compare(overlay.visible, false);

            // Escape dismisses power menu.
            lockScreen.togglePowerMenu();
            wait(20);
            compare(overlay.visible, true);
            keyClick(Qt.Key_Escape);
            compare(lockScreen.powerMenuOpen, false);
            compare(overlay.visible, false);

            // Power buttons close modal first and trigger systemctl subcommand.
            const cases = [
                { btn: suspendBtn, subcmd: "suspend" },
                { btn: rebootBtn, subcmd: "reboot" },
                { btn: poweroffBtn, subcmd: "poweroff" }
            ];
            for (let i = 0; i < cases.length; i++) {
                lockScreen.pendingPowerAction = "";
                powerProc.running = false;
                powerProc.command = [];
                lockScreen.togglePowerMenu();
                wait(20);
                compare(lockScreen.powerMenuOpen, true);
                if (cases[i].subcmd === "suspend") {
                    mouseClick(cases[i].btn);
                } else {
                    // Destructive actions require 2-tap confirmation within 3s.
                    mouseClick(cases[i].btn);
                    compare(lockScreen.powerConfirmAction, cases[i].subcmd);
                    compare(lockScreen.powerMenuOpen, true);
                    compare(powerProc.running, false);
                    mouseClick(cases[i].btn);
                    compare(lockScreen.powerConfirmAction, "");
                }
                compare(lockScreen.powerMenuOpen, false);
                compare(overlay.visible, false);
                compare(powerProc.command.length, 2);
                compare(powerProc.command[0], "systemctl");
                compare(powerProc.command[1], cases[i].subcmd);
                compare(powerProc.running, true);
                if (cases[i].subcmd === "suspend") {
                    compare(lockScreen.pendingPowerAction, "");
                } else {
                    compare(lockScreen.pendingPowerAction, cases[i].subcmd);
                }
            }

            // unlock() resets powerMenuOpen and pendingPowerAction.
            lockScreen.togglePowerMenu();
            compare(lockScreen.powerMenuOpen, true);
            lockScreen.unlock();
            compare(lockScreen.powerMenuOpen, false);
            compare(lockScreen.pendingPowerAction, "");
        }

        function test_pending_power_overlay_and_duplicate_tap_guard() {
            lockScreen.lock();
            const surf = _createSurface(1280, 800);
            const pendingOverlay = _findByObjectName(surf, "lockPendingPowerOverlay");
            const pendingLabel = _findByObjectName(surf, "lockPendingPowerLabel");
            const rebootBtn = _findByObjectName(surf, "lockPowerRebootBtn");
            let powerProc = null;
            let clearTimer = null;
            for (let p = 0; p < lockScreen.data.length; p++) {
                const obj = lockScreen.data[p];
                if (obj && obj.objectName === "lockPowerProc") powerProc = obj;
                if (obj && obj.objectName === "lockPendingPowerClearTimer") clearTimer = obj;
            }
            verify(pendingOverlay !== null && pendingLabel !== null && rebootBtn !== null);
            verify(powerProc !== null && clearTimer !== null);
            compare(pendingOverlay.z, 12);
            compare(pendingOverlay.enabled, false);
            compare(pendingOverlay.visible, false);
            compare(clearTimer.interval, 15000);
            compare(clearTimer.repeat, false);

            // Two-tap reboot sets pendingPowerAction, shows overlay, stays locked, preserves systemctl command.
            lockScreen.togglePowerMenu();
            wait(20);
            mouseClick(rebootBtn);
            mouseClick(rebootBtn);
            compare(lockScreen.locked, true);
            compare(lockScreen.pendingPowerAction, "reboot");
            compare(pendingOverlay.visible, true);
            compare(pendingLabel.text, "Rebooting…");
            Config.setStateValue("shell.locale", "ja");
            compare(pendingLabel.text, "再起動しています…");
            Config.setStateValue("shell.locale", "en");
            compare(powerProc.command, ["systemctl", "reboot"]);
            compare(clearTimer.running, true);

            // Duplicate reboot/poweroff requests while pending must be ignored.
            powerProc.running = false;
            lockScreen._requestConfirmedPower("poweroff");
            compare(lockScreen.powerConfirmAction, "");
            lockScreen._runSystemctl("poweroff");
            lockScreen._runSystemctl("reboot");
            compare(lockScreen.pendingPowerAction, "reboot");
            compare(powerProc.running, false);
            compare(powerProc.command, ["systemctl", "reboot"]);

            // 15s safety timer clears pending state.
            clearTimer.triggered();
            compare(lockScreen.pendingPowerAction, "");
            compare(pendingOverlay.visible, false);

            // Poweroff text in en and ja, cleared by unlock().
            lockScreen._runSystemctl("poweroff");
            compare(lockScreen.locked, true);
            compare(lockScreen.pendingPowerAction, "poweroff");
            compare(pendingOverlay.visible, true);
            compare(pendingLabel.text, "Shutting down…");
            Config.setStateValue("shell.locale", "ja");
            compare(pendingLabel.text, "シャットダウンしています…");
            Config.setStateValue("shell.locale", "en");
            compare(powerProc.command, ["systemctl", "poweroff"]);
            lockScreen.unlock();
            compare(lockScreen.pendingPowerAction, "");
            compare(pendingOverlay.visible, false);
        }

        function test_pin_auto_submits_on_sixth_digit() {
            lockScreen.lock();
            const surf = _createSurface(1280, 800);
            const keypad = _findByObjectName(surf, "lockPinKeypad");
            verify(keypad !== null);
            compare(_findByObjectName(surf, "pinKey_go"), null);
            compare(_findByObjectName(surf, "pinKeyVisual_go"), null);

            let pamAuth = null;
            for (let i = 0; i < lockScreen.data.length; i++) {
                const obj = lockScreen.data[i];
                if (obj && obj.authState !== undefined && typeof obj.appendChar === "function") {
                    pamAuth = obj;
                    break;
                }
            }
            verify(pamAuth !== null, "Expected PamAuthService instance on LockScreen");

            let busySeen = false;
            const onBusy = function() {
                if (pamAuth.busy) busySeen = true;
            };
            pamAuth.busyChanged.connect(onBusy);
            try {
                const digits = ["1", "2", "3", "4", "5"];
                for (let j = 0; j < digits.length; j++) {
                    const keyItem = _findByObjectName(surf, "pinKey_" + digits[j]);
                    verify(keyItem !== null);
                    mouseClick(keyItem);
                }
                compare(keypad.inputText, "12345");
                compare(pamAuth.busy, false);
                compare(busySeen, false);

                const key6 = _findByObjectName(surf, "pinKey_6");
                verify(key6 !== null);
                mouseClick(key6);
                verify(busySeen, "Expected 6th digit to trigger auto-submit via PamAuthService");
                compare(pamAuth.inputText, "");
            } finally {
                pamAuth.busyChanged.disconnect(onBusy);
            }
        }
    }
}
