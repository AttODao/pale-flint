import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/compositor"
import "../../shell/services"
import "../../shell/surfaces"
import "../../shell/core/NotificationWakeModel.js" as WakeModel
import "../../shell/core/BackgroundAudioModel.js" as AudioModel

Item {
    id: root
    width: 400
    height: 400

    IdleService {
        id: idleService
    }

    LockScreen {
        id: lockScreen
    }

    SignalSpy { id: dpmsSpy; target: idleService; signalName: "dpmsChanged" }
    SignalSpy { id: darkResumedSpy; target: idleService; signalName: "darkResumed" }
    SignalSpy { id: lockReqSpy; target: idleService; signalName: "lockRequested" }
    SignalSpy { id: userInteractSpy; target: lockScreen; signalName: "userInteracted" }

    TestCase {
        name: "NotificationWakeTests"

        property var adapter: null

        function _findChild(obj, name) {
            const list = (obj && obj.data) ? obj.data : [];
            for (let i = 0; i < list.length; i++) {
                if (list[i] && list[i].objectName === name) {
                    return list[i];
                }
            }
            return null;
        }

        function init() {
            Config.resetToDefaults();
            Profile.hardwareInputAttached = false;
            idleService.locked = false;
            idleService.inhibited = false;
            idleService.isCharging = false;
            idleService.acOnline = false;
            idleService.cancelNotificationPeek(false);
            if (lockScreen.locked) lockScreen.unlock();
            adapter = CompositorAdapter.selectBackend("mock");
            adapter.loadFixtureObject({
                monitors: [
                    { id: 0, name: "DSI-1", width: 2400, height: 1600, transform: 0, focused: true, activeWorkspaceId: 1, dpmsStatus: false }
                ],
                workspaces: [{ id: 1, name: "1", monitorName: "DSI-1", active: true }],
                toplevels: []
            });
            dpmsSpy.clear();
            darkResumedSpy.clear();
            lockReqSpy.clear();
            userInteractSpy.clear();
            adapter.commandLog = [];
            const onResumeDarkProc = _findChild(idleService, "onResumeDarkProc");
            const onResumeProc = _findChild(idleService, "onResumeProc");
            const onSleepProc = _findChild(idleService, "onSleepProc");
            const userWakeProc = _findChild(idleService, "userWakeProc");
            const suspendProc = _findChild(idleService, "suspendProc");
            if (onResumeDarkProc) onResumeDarkProc.running = false;
            if (onResumeProc) onResumeProc.running = false;
            if (onSleepProc) onSleepProc.running = false;
            if (userWakeProc) userWakeProc.running = false;
            if (suspendProc) suspendProc.running = false;
        }

        function test_parseSleepWatchEvent() {
            let ev = WakeModel.parseSleepWatchEvent('{"sleeping":true}');
            compare(ev.valid, true);
            compare(ev.sleeping, true);
            compare(ev.dark, false);
            compare(ev.reason, "");

            ev = WakeModel.parseSleepWatchEvent('{"sleeping":false}');
            compare(ev.valid, true);
            compare(ev.sleeping, false);
            compare(ev.dark, false);
            compare(ev.reason, "user");

            const darkReasons = ["wowlan", "rtc", "dark"];
            for (let i = 0; i < darkReasons.length; i++) {
                const r = darkReasons[i];
                ev = WakeModel.parseSleepWatchEvent('{"sleeping":false,"dark":true,"reason":"' + r + '"}');
                compare(ev.valid, true);
                compare(ev.sleeping, false);
                compare(ev.dark, true);
                compare(ev.reason, r);
            }

            ev = WakeModel.parseSleepWatchEvent('{"sleeping":false,"dark":false,"reason":"user"}');
            compare(ev.valid, true);
            compare(ev.dark, false);
            compare(ev.reason, "user");

            const badInputs = ["", "   ", "not json", "{}", '{"sleeping":"yes"}', null, 42];
            for (let j = 0; j < badInputs.length; j++) {
                ev = WakeModel.parseSleepWatchEvent(badInputs[j]);
                compare(ev.valid, false);
                compare(ev.sleeping, false);
                compare(ev.dark, false);
                compare(ev.reason, "");
            }
        }

        function test_isLidClosedText() {
            compare(WakeModel.isLidClosedText("closed"), true);
            compare(WakeModel.isLidClosedText("  CLOSED\n"), true);
            compare(WakeModel.isLidClosedText("state:      closed\n"), true);
            compare(WakeModel.isLidClosedText("state:      open\n"), false);
            compare(WakeModel.isLidClosedText("open"), false);
            compare(WakeModel.isLidClosedText(""), false);
            compare(WakeModel.isLidClosedText(null), false);
            compare(WakeModel.isLidClosedText(undefined), false);
        }

        function test_shouldWakeForNotification() {
            const normalRec = { urgency: "normal", transient: false };
            const critRec = { urgency: "critical", transient: false };
            const lowRec = { urgency: "low", transient: false };
            const transRec = { urgency: "critical", transient: true };

            // Cover open, locked, DPMS off -> wake + chime
            let d = WakeModel.shouldWakeForNotification(normalRec, {
                locked: true, dpmsOff: true, dnd: false, lidClosed: false,
                wakeScreenOnLock: true, peekDurationSec: 6, chimeEnabled: true, gameModeActive: false
            });
            compare(d.wakeScreen, true);
            compare(d.playChime, true);
            compare(d.peekSeconds, 6);

            // Cover closed -> strict dark, still plays chime
            d = WakeModel.shouldWakeForNotification(critRec, {
                locked: true, dpmsOff: true, dnd: false, lidClosed: true,
                wakeScreenOnLock: true, peekDurationSec: 8, chimeEnabled: true, gameModeActive: false
            });
            compare(d.wakeScreen, false);
            compare(d.playChime, true);
            compare(d.peekSeconds, 0);

            // DND / transient / null -> neither wake nor chime
            d = WakeModel.shouldWakeForNotification(critRec, {
                locked: true, dpmsOff: true, dnd: true, lidClosed: false,
                wakeScreenOnLock: true, peekDurationSec: 6, chimeEnabled: true, gameModeActive: false
            });
            compare(d.wakeScreen, false);
            compare(d.playChime, false);
            compare(d.peekSeconds, 0);

            d = WakeModel.shouldWakeForNotification(transRec, {
                locked: true, dpmsOff: true, dnd: false, lidClosed: false,
                wakeScreenOnLock: true, peekDurationSec: 6, chimeEnabled: true, gameModeActive: false
            });
            compare(d.wakeScreen, false);
            compare(d.playChime, false);

            d = WakeModel.shouldWakeForNotification(null, {
                locked: true, dpmsOff: true, dnd: false, lidClosed: false,
                wakeScreenOnLock: true, peekDurationSec: 6, chimeEnabled: true, gameModeActive: false
            });
            compare(d.wakeScreen, false);
            compare(d.playChime, false);

            // Low urgency -> neither wake nor chime
            d = WakeModel.shouldWakeForNotification(lowRec, {
                locked: true, dpmsOff: true, dnd: false, lidClosed: false,
                wakeScreenOnLock: true, peekDurationSec: 6, chimeEnabled: true, gameModeActive: false
            });
            compare(d.wakeScreen, false);
            compare(d.playChime, false);

            // Game mode unlocked suppresses chime; game mode locked allows chime
            d = WakeModel.shouldWakeForNotification(normalRec, {
                locked: false, dpmsOff: false, dnd: false, lidClosed: false,
                wakeScreenOnLock: true, peekDurationSec: 6, chimeEnabled: true, gameModeActive: true
            });
            compare(d.wakeScreen, false);
            compare(d.playChime, false);

            d = WakeModel.shouldWakeForNotification(normalRec, {
                locked: true, dpmsOff: true, dnd: false, lidClosed: false,
                wakeScreenOnLock: true, peekDurationSec: 6, chimeEnabled: true, gameModeActive: true
            });
            compare(d.wakeScreen, true);
            compare(d.playChime, true);

            // Screen already on -> no wake, chime still allowed
            d = WakeModel.shouldWakeForNotification(normalRec, {
                locked: true, dpmsOff: false, dnd: false, lidClosed: false,
                wakeScreenOnLock: true, peekDurationSec: 6, chimeEnabled: true, gameModeActive: false
            });
            compare(d.wakeScreen, false);
            compare(d.playChime, true);

            // Duration clamping
            d = WakeModel.shouldWakeForNotification(normalRec, {
                locked: true, dpmsOff: true, dnd: false, lidClosed: false,
                wakeScreenOnLock: true, peekDurationSec: 1, chimeEnabled: false, gameModeActive: false
            });
            compare(d.peekSeconds, 2);
            compare(d.playChime, false);

            d = WakeModel.shouldWakeForNotification(normalRec, {
                locked: true, dpmsOff: true, dnd: false, lidClosed: false,
                wakeScreenOnLock: true, peekDurationSec: 99, chimeEnabled: false, gameModeActive: false
            });
            compare(d.peekSeconds, 30);

            d = WakeModel.shouldWakeForNotification(normalRec, {
                locked: true, dpmsOff: true, dnd: false, lidClosed: false,
                wakeScreenOnLock: true, peekDurationSec: 0, chimeEnabled: false, gameModeActive: false
            });
            compare(d.peekSeconds, 6);
        }

        function test_idleServiceDarkResumeAndPeekAndAcSuspend() {
            const onResumeDarkProc = _findChild(idleService, "onResumeDarkProc");
            const onResumeProc = _findChild(idleService, "onResumeProc");
            const userWakeProc = _findChild(idleService, "userWakeProc");
            const notifyPeekTimer = _findChild(idleService, "notifyPeekTimer");
            const suspendMonitor = _findChild(idleService, "suspendMonitor");
            const suspendProc = _findChild(idleService, "suspendProc");
            verify(onResumeDarkProc !== null);
            verify(onResumeProc !== null);
            verify(userWakeProc !== null);
            verify(notifyPeekTimer !== null);
            verify(suspendMonitor !== null);
            verify(suspendProc !== null);
            compare(onResumeDarkProc.command[0], "pale-flint-power-toggle");
            compare(onResumeDarkProc.command[1], "--on-resume");
            compare(onResumeDarkProc.command[2], "--dark");
            compare(userWakeProc.command[0], "pale-flint-power-toggle");
            compare(userWakeProc.command[1], "--user-wake");

            // Dark resume does NOT emit dpmsChanged(true) and clears peek state
            idleService.locked = true;
            idleService.startNotificationPeek(6);
            compare(idleService.notificationPeekActive, true);
            dpmsSpy.clear();
            darkResumedSpy.clear();
            idleService._handleSleepWatchLine('{"sleeping":false,"dark":true,"reason":"wowlan"}');
            compare(onResumeDarkProc.running, true);
            compare(onResumeProc.running, false);
            compare(dpmsSpy.count, 0);
            compare(darkResumedSpy.count, 1);
            compare(darkResumedSpy.signalArguments[0][0], "wowlan");
            compare(idleService.notificationPeekActive, false);
            compare(notifyPeekTimer.running, false);

            // Start peek clamps duration and turns monitor on
            adapter.commandLog = [];
            dpmsSpy.clear();
            idleService.startNotificationPeek(1);
            compare(idleService.notificationPeekActive, true);
            compare(notifyPeekTimer.interval, 2000);
            compare(notifyPeekTimer.running, true);
            compare(dpmsSpy.count, 1);
            compare(dpmsSpy.signalArguments[0][0], true);
            compare(adapter.commandLog[0].command, "setMonitorPower");
            compare(adapter.commandLog[0].args.on, true);

            // Cancel peek keeping display on triggers userWakeProc and rearms
            dpmsSpy.clear();
            idleService.cancelNotificationPeek(true);
            compare(idleService.notificationPeekActive, false);
            compare(notifyPeekTimer.running, false);
            compare(userWakeProc.running, true);
            compare(dpmsSpy.count, 0);

            // Timer expiry while locked turns display off cleanly
            adapter.commandLog = [];
            dpmsSpy.clear();
            idleService.startNotificationPeek(6);
            compare(notifyPeekTimer.interval, 6000);
            adapter.commandLog = [];
            dpmsSpy.clear();
            notifyPeekTimer.triggered();
            compare(idleService.notificationPeekActive, false);
            compare(dpmsSpy.count, 1);
            compare(dpmsSpy.signalArguments[0][0], false);
            compare(adapter.commandLog[0].command, "setMonitorPower");
            compare(adapter.commandLog[0].args.on, false);

            // AC suspend skip when suspendOnAc is false and charging or acOnline
            Config.loadConfigObject({ profile: "tablet", idle: { suspendOnAc: false, suspendAfterSec: 300 } });
            wait(20);
            compare(suspendProc.command, ["pale-flint-power-toggle", "--idle-suspend", "--no-suspend-on-ac"]);
            idleService.isCharging = true;
            suspendProc.running = false;
            lockReqSpy.clear();
            suspendMonitor.isIdle = true;
            compare(lockReqSpy.count, 1);
            compare(suspendProc.running, false);

            // acOnline true with isCharging false (USB SDP / charge limit) also skips suspend
            suspendMonitor.isIdle = false;
            idleService.isCharging = false;
            idleService.acOnline = true;
            lockReqSpy.clear();
            suspendMonitor.isIdle = true;
            compare(lockReqSpy.count, 1);
            compare(suspendProc.running, false);

            // Unplugged still suspends via pale-flint-power-toggle
            suspendMonitor.isIdle = false;
            idleService.acOnline = false;
            suspendMonitor.isIdle = true;
            compare(suspendProc.running, true);
            compare(suspendProc.command, ["pale-flint-power-toggle", "--idle-suspend", "--no-suspend-on-ac"]);
        }

        function test_lockScreenPreparePeekAndUserInteracted() {
            Config.loadConfigObject({ profile: "tablet", lockScreen: { twoStage: true } });
            wait(20);
            lockScreen.lock();
            compare(lockScreen.locked, true);
            compare(lockScreen.stage, "cover");

            userInteractSpy.clear();
            lockScreen.revealAuth();
            compare(lockScreen.stage, "auth");
            compare(userInteractSpy.count, 1);

            lockScreen.prepareForNotificationPeek();
            compare(lockScreen.stage, "cover");

            // Modifier key on cover does not emit userInteracted
            userInteractSpy.clear();
            const consumedMod = lockScreen._handleBeforeKey({ key: Qt.Key_Shift });
            compare(consumedMod, true);
            compare(userInteractSpy.count, 0);
            compare(lockScreen.stage, "cover");

            // Non-modifier key on cover emits userInteracted and advances to auth
            const consumedKey = lockScreen._handleBeforeKey({ key: Qt.Key_A });
            compare(consumedKey, false);
            compare(userInteractSpy.count, 1);
            compare(lockScreen.stage, "auth");

            userInteractSpy.clear();
            lockScreen.togglePowerMenu();
            compare(userInteractSpy.count, 1);
            compare(lockScreen.powerMenuOpen, true);

            userInteractSpy.clear();
            lockScreen.unlock();
            compare(userInteractSpy.count, 1);
            compare(lockScreen.locked, false);
        }

        function test_backgroundAudioExemptsNotificationStreams() {
            const dump = JSON.stringify([
                {
                    id: 101,
                    type: "PipeWire:Interface:Node",
                    info: {
                        props: {
                            "media.class": "Stream/Output/Audio",
                            "media.role": "Notification",
                            "node.name": "custom-notif-node",
                            "application.name": "SomeNotifier",
                            "application.process.binary": "notifier"
                        }
                    }
                },
                {
                    id: 102,
                    type: "PipeWire:Interface:Node",
                    info: {
                        props: {
                            "media.class": "Stream/Output/Audio",
                            "node.name": "chime",
                            "application.name": "pale-flint-notify",
                            "application.process.binary": "custom"
                        }
                    }
                },
                {
                    id: 103,
                    type: "PipeWire:Interface:Node",
                    info: {
                        props: {
                            "media.class": "Stream/Output/Audio",
                            "node.name": "audio-out",
                            "application.name": "sound-helper",
                            "application.process.binary": "pw-play"
                        }
                    }
                },
                {
                    id: 104,
                    type: "PipeWire:Interface:Node",
                    info: {
                        props: {
                            "media.class": "Stream/Output/Audio",
                            "media.role": "Music",
                            "node.name": "music-player",
                            "application.name": "MusicApp",
                            "application.process.binary": "music-app",
                            "application.process.id": 4242
                        }
                    }
                }
            ]);

            const parsed = AudioModel.parsePwDump(dump);
            compare(parsed.length, 1);
            compare(parsed[0].id, 104);
            compare(AudioModel.isExcludedStream("foo", "bar", "baz", "Notification"), true);
            compare(AudioModel.isExcludedStream("foo", "pale-flint-notify", "baz", ""), true);
            compare(AudioModel.isExcludedStream("foo", "bar", "pw-play", ""), true);
            compare(AudioModel.isExcludedStream("foo", "bar", "baz", "Music"), false);
        }
    }
}
