import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/services"

TestCase {
    id: testCase
    name: "NotificationTests"

    NotificationStore {
        id: store
        defaultTimeoutMs: 4000
    }

    function init() {
        Config.resetToDefaults();
        store.clearAll();
        store.fullscreenSuppress = false;
        store.badgeKeyResolver = null;
    }

    function test_historyOrderingAndUnreadCount() {
        store.pushNotification({
            appName: "Thunderbird",
            desktopEntry: "thunderbird",
            summary: "First mail",
            body: "Hello"
        }, 1000);
        store.pushNotification({
            appName: "Hermes",
            desktopEntry: "com.nousresearch.hermes",
            summary: "Second alert",
            body: "Build complete"
        }, 2000);

        compare(store.history.length, 2);
        // Newest-first ordering.
        compare(store.history[0].summary, "Second alert");
        compare(store.history[1].summary, "First mail");
        compare(store.unreadCount, 2);
        compare(store.badgeCountFor("thunderbird"), 1);
        compare(store.badgeCountFor("com.nousresearch.hermes"), 1);

        store.markAllRead();
        compare(store.unreadCount, 0);
        compare(store.badgeCountFor("thunderbird"), 0);
    }

    function test_dndSuppressionAndStatePersistence() {
        verify(!store.dnd);
        store.setDnd(true);
        verify(store.dnd);
        // Persisted to runtime stateData without mutating declarative configData.
        compare(Config.stateData.notifications.dnd, true);
        compare(Config.configData.notifications.dnd, false);

        // Normal notification is recorded in history but suppressed from toasts.
        store.pushNotification({
            appName: "Chat",
            summary: "Quiet message",
            urgency: "normal"
        }, 1000);
        compare(store.history.length, 1);
        compare(store.toasts.length, 0);

        // Critical notification still displays a toast under DND.
        store.pushNotification({
            appName: "Battery",
            summary: "Battery critically low",
            urgency: "critical"
        }, 1500);
        compare(store.history.length, 2);
        compare(store.toasts.length, 1);
        compare(store.toasts[0].summary, "Battery critically low");
    }

    function test_toastExpiryPreservesHistory() {
        store.pushNotification({
            appName: "AppA",
            summary: "Short toast",
            expireTimeoutMs: 2000
        }, 1000);
        store.pushNotification({
            appName: "AppB",
            summary: "Long toast",
            expireTimeoutMs: 6000
        }, 1000);

        compare(store.toasts.length, 2);
        compare(store.history.length, 2);

        // At t=3500ms, Short toast (expiresAt 3000) expires while Long toast (expiresAt 7000) remains.
        compare(store.expireToasts(3500), true);
        compare(store.toasts.length, 1);
        compare(store.toasts[0].summary, "Long toast");
        compare(store.history.length, 2);

        // At t=8000ms, Long toast also expires; history remains intact.
        compare(store.expireToasts(8000), true);
        compare(store.toasts.length, 0);
        compare(store.history.length, 2);
    }

    function test_dismissNotificationAndDroidloomBadgeResolver() {
        store.badgeKeyResolver = function(entry) {
            if (entry.appName === "DroidloomBridge") return "android.example.chat";
            return "";
        };

        const rec = store.pushNotification({
            appName: "DroidloomBridge",
            summary: "Android DM"
        }, 5000);

        compare(store.badgeCountFor("android.example.chat"), 1);
        compare(store.toasts.length, 1);

        store.dismissNotification(rec.id);
        compare(store.history.length, 0);
        compare(store.toasts.length, 0);
        compare(store.badgeCountFor("android.example.chat"), 0);
    }

    function test_toastExpiryPaused_extendsLifetime() {
        store.pushNotification({
            appName: "Browser",
            summary: "Download finished",
            expireTimeoutMs: 2000
        }, 1000);
        compare(store.toasts.length, 1);

        // Pause while hovering on desktop: toast does not expire even past initial 3000ms deadline.
        store.toastExpiryPaused = true;
        compare(store.expireToasts(2500), false);
        compare(store.toasts.length, 1);
        compare(store.expireToasts(5000), false);
        compare(store.toasts.length, 1);

        // Resume after pointer leaves: remaining lifetime is preserved (~2000ms from 5000ms -> 7000ms).
        store.toastExpiryPaused = false;
        compare(store.expireToasts(6000), false);
        compare(store.toasts.length, 1);
        compare(store.expireToasts(7500), true);
        compare(store.toasts.length, 0);
    }
}
