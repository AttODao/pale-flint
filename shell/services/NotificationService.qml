// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import "../core"

Scope {
    id: root

    // Delegate pure history, DND, toast queue, and app-badge state to NotificationStore.
    property alias dnd: store.dnd
    property alias manualDnd: store.manualDnd
    property alias focusDndLease: store.focusDndLease
    property alias focusDndRemainingSec: store.focusDndRemainingSec
    property alias history: store.history
    property alias toasts: store.toasts
    property alias unreadCount: store.unreadCount
    property alias appBadges: store.appBadges
    property alias fullscreenSuppress: store.fullscreenSuppress
    property alias toastExpiryPaused: store.toastExpiryPaused
    property alias badgeKeyResolver: store.badgeKeyResolver
    property alias isAndroidResolver: store.isAndroidResolver

    // Map numeric notification ID -> live Quickshell Notification object for action invocation / dismissal.
    property var _liveObjects: ({})

    signal notificationArrived(var record)
    signal actionInvoked(int notifId, string actionIdentifier)

    NotificationStore {
        id: store
    }

    NotificationServer {
        id: server
        keepOnReload: true
        persistenceSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        actionsSupported: true
        imageSupported: true

        onNotification: function(notif) {
            if (!notif) return;
            notif.tracked = true;

            let urgencyStr = "normal";
            if (notif.urgency === NotificationUrgency.Low) urgencyStr = "low";
            else if (notif.urgency === NotificationUrgency.Critical) urgencyStr = "critical";

            const acts = [];
            if (notif.actions && notif.actions.length) {
                for (let i = 0; i < notif.actions.length; i++) {
                    const a = notif.actions[i];
                    if (a) {
                        acts.push({ identifier: String(a.identifier || ""), text: String(a.text || "") });
                    }
                }
            }

            const timeoutMs = (typeof notif.expireTimeout === "number" && notif.expireTimeout > 0)
                ? Math.round(notif.expireTimeout * 1000)
                : store.defaultTimeoutMs;

            const rec = store.pushNotification({
                appName: notif.appName || "App",
                appIcon: notif.appIcon || "",
                desktopEntry: notif.desktopEntry || "",
                summary: notif.summary || "",
                body: notif.body || "",
                urgency: urgencyStr,
                actions: acts,
                transient: !!notif.transient,
                expireTimeoutMs: timeoutMs
            });

            const live = Object.assign({}, root._liveObjects);
            live[rec.id] = notif;
            root._liveObjects = live;

            notif.closed.connect(function() {
                store.dismissToast(rec.id);
                const nextLive = Object.assign({}, root._liveObjects);
                delete nextLive[rec.id];
                root._liveObjects = nextLive;
            });

            root.notificationArrived(rec);
        }
    }

    Timer {
        id: expiryTimer
        interval: 500
        repeat: true
        running: store.toasts.length > 0
        onTriggered: store.expireToasts(Date.now())
    }

    function setDnd(enabled) { store.setDnd(enabled); }
    function setFocusDndLease(active, remainingSec) { store.setFocusDndLease(active, remainingSec); }
    function toggleDnd() { store.toggleDnd(); }
    function pushNotification(entry, nowMs) {
        const rec = store.pushNotification(entry, nowMs);
        root.notificationArrived(rec);
        return rec;
    }
    function badgeCountFor(appId) { return store.badgeCountFor(appId); }
    function markAllRead() { store.markAllRead(); }

    function dismissToast(id) {
        store.dismissToast(id);
    }

    function dismissNotification(id) {
        const live = _liveObjects[id];
        if (live) {
            live.dismiss();
        }
        store.dismissNotification(id);
    }

    function clearAll() {
        const keys = Object.keys(_liveObjects);
        for (let i = 0; i < keys.length; i++) {
            const obj = _liveObjects[keys[i]];
            if (obj) obj.dismiss();
        }
        _liveObjects = ({});
        store.clearAll();
    }

    function invokeAction(notifId, actionIdentifier) {
        const live = _liveObjects[notifId];
        if (live && live.actions) {
            for (let i = 0; i < live.actions.length; i++) {
                const act = live.actions[i];
                if (act && act.identifier === actionIdentifier) {
                    act.invoke();
                    break;
                }
            }
        }
        root.actionInvoked(notifId, String(actionIdentifier || ""));
        store.dismissToast(notifId);
    }
}
