import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/surfaces"

Item {
    id: root
    width: 400
    height: 400

    LockScreen {
        id: lockScreen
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

    TestCase {
        name: "LockScreenUnlock"

        function init() {
            engagedSpy.clear();
            releasedSpy.clear();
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
    }
}
