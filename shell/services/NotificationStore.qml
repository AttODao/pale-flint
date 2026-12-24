// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"

// Pure notification history, DND, toast queue, and app-badge controller
// (zero Quickshell imports so qmltestrunner runs cleanly offscreen).
QtObject {
    id: root

    property int defaultTimeoutMs: 5000
    property int maxHistory: 100
    property int maxVisibleToasts: 4
    property bool fullscreenSuppress: false
    property bool toastExpiryPaused: false
    property double _lastExpireCheckMs: 0

    // Newest-first arrays of plain notification records.
    property var history: []
    property var toasts: []
    property var appBadges: ({})
    property int unreadCount: 0
    property int _nextId: 1

    // Optional hooks for Android / Droidloom normalization and tagging.
    property var badgeKeyResolver: null
    property var isAndroidResolver: null

    // Manual DND persisted in runtime state.json via Config.setStateValue("notifications.dnd", ...).
    readonly property bool manualDnd: !!(Config.mergedData && Config.mergedData.notifications && Config.mergedData.notifications.dnd)
    // Transient Focus Auto-DND lease (never persisted to state.json or config.json, never clobbers manualDnd).
    property bool focusDndLease: false
    property int focusDndRemainingSec: 0
    readonly property bool dnd: manualDnd || focusDndLease

    signal notificationAdded(var item)
    signal toastAdded(var item)
    signal notificationDismissed(int id)

    function _dropNonCriticalToasts() {
        const kept = [];
        for (let i = 0; i < toasts.length; i++) {
            const u = toasts[i] && toasts[i].urgency;
            if (u === 2 || u === "critical") {
                kept.push(toasts[i]);
            }
        }
        if (kept.length !== toasts.length) {
            toasts = kept;
        }
    }

    function setDnd(enabled) {
        const next = !!enabled;
        Config.setStateValue("notifications.dnd", next);
        if (next) {
            toasts = [];
        } else {
            focusDndLease = false;
            focusDndRemainingSec = 0;
        }
    }

    function setFocusDndLease(active, remainingSec) {
        const next = !!active;
        const rem = Math.max(0, Math.round(Number(remainingSec) || 0));
        focusDndLease = next;
        focusDndRemainingSec = next ? rem : 0;
        if (next) {
            _dropNonCriticalToasts();
        }
    }

    function toggleDnd() {
        setDnd(!dnd);
    }

    function badgeKeyFor(entry) {
        if (!entry) return "";
        if (typeof badgeKeyResolver === "function") {
            const custom = badgeKeyResolver(entry);
            if (custom && String(custom).length > 0) {
                return String(custom).toLowerCase();
            }
        }
        const raw = entry.desktopEntry || entry.appId || entry.appName || "";
        return String(raw).toLowerCase();
    }

    function badgeCountFor(appId) {
        const key = String(appId || "").toLowerCase();
        if (!key || !appBadges) return 0;
        return Number(appBadges[key] || 0);
    }

    function _rebuildBadges(items) {
        const counts = {};
        for (let i = 0; i < items.length; i++) {
            const key = badgeKeyFor(items[i]);
            if (key.length > 0 && !items[i].read) {
                counts[key] = (counts[key] || 0) + 1;
            }
        }
        appBadges = counts;
    }

    function _recountUnread(items) {
        let count = 0;
        for (let i = 0; i < items.length; i++) {
            if (!items[i].read) count++;
        }
        unreadCount = count;
    }

    function pushNotification(entry, nowMs) {
        const ts = (typeof nowMs === "number") ? nowMs : Date.now();
        const id = (entry && typeof entry.id === "number" && entry.id > 0) ? entry.id : (_nextId++);
        if (id >= _nextId) {
            _nextId = id + 1;
        }

        const urgency = String((entry && entry.urgency) || "normal").toLowerCase();
        const isPersistent = !!(entry && entry.expireTimeoutMs === 0 && urgency === "critical");
        const timeoutMs = (entry && typeof entry.expireTimeoutMs === "number" && entry.expireTimeoutMs > 0)
            ? entry.expireTimeoutMs
            : (urgency === "critical" ? 10000 : defaultTimeoutMs);

        const isAndroid = !!(entry && entry.isAndroid)
            || (typeof isAndroidResolver === "function" && !!isAndroidResolver(entry));

        const record = {
            id: id,
            appName: String((entry && entry.appName) || "System"),
            appIcon: String((entry && entry.appIcon) || ""),
            desktopEntry: String((entry && entry.desktopEntry) || ""),
            summary: String((entry && entry.summary) || ""),
            body: String((entry && entry.body) || ""),
            urgency: urgency,
            actions: (entry && Array.isArray(entry.actions)) ? entry.actions : [],
            transient: !!(entry && entry.transient),
            persistent: isPersistent,
            isAndroid: isAndroid,
            timestampMs: ts,
            expiresAtMs: isPersistent ? 0 : (ts + timeoutMs),
            read: false
        };

        // Prepend newest-first unless transient-only.
        if (!record.transient) {
            const nextHistory = [record];
            for (let i = 0; i < history.length && nextHistory.length < maxHistory; i++) {
                if (history[i].id !== record.id) {
                    nextHistory.push(history[i]);
                }
            }
            history = nextHistory;
            _recountUnread(history);
            _rebuildBadges(history);
        }

        notificationAdded(record);

        // Critical notifications bypass DND/fullscreen suppression; normal/low respect both.
        const suppressed = (dnd || fullscreenSuppress) && urgency !== "critical";
        if (!suppressed) {
            const nextToasts = [record];
            for (let j = 0; j < toasts.length && nextToasts.length < maxVisibleToasts; j++) {
                if (toasts[j].id !== record.id) {
                    nextToasts.push(toasts[j]);
                }
            }
            toasts = nextToasts;
            if (_lastExpireCheckMs <= 0 || ts > _lastExpireCheckMs) {
                _lastExpireCheckMs = ts;
            }
            toastAdded(record);
        }

        return record;
    }

    function dismissToast(id) {
        const next = [];
        for (let i = 0; i < toasts.length; i++) {
            if (toasts[i].id !== id) {
                next.push(toasts[i]);
            }
        }
        toasts = next;
    }

    function dismissNotification(id) {
        dismissToast(id);
        const next = [];
        for (let i = 0; i < history.length; i++) {
            if (history[i].id !== id) {
                next.push(history[i]);
            }
        }
        history = next;
        _recountUnread(history);
        _rebuildBadges(history);
        notificationDismissed(id);
    }

    function clearAll() {
        history = [];
        toasts = [];
        appBadges = ({});
        unreadCount = 0;
        toastExpiryPaused = false;
        _lastExpireCheckMs = 0;
    }

    function markAllRead() {
        const next = [];
        for (let i = 0; i < history.length; i++) {
            const item = history[i];
            next.push({
                id: item.id,
                appName: item.appName,
                appIcon: item.appIcon,
                desktopEntry: item.desktopEntry,
                summary: item.summary,
                body: item.body,
                urgency: item.urgency,
                actions: item.actions,
                transient: item.transient,
                persistent: !!item.persistent,
                isAndroid: !!item.isAndroid,
                timestampMs: item.timestampMs,
                expiresAtMs: item.expiresAtMs,
                read: true
            });
        }
        history = next;
        unreadCount = 0;
        appBadges = ({});
    }

    function expireToasts(nowMs) {
        const ts = (typeof nowMs === "number") ? nowMs : Date.now();
        if (toastExpiryPaused) {
            const delta = (_lastExpireCheckMs > 0 && ts > _lastExpireCheckMs) ? (ts - _lastExpireCheckMs) : 0;
            if (delta > 0 && toasts.length > 0) {
                const extended = [];
                for (let k = 0; k < toasts.length; k++) {
                    const copy = Object.assign({}, toasts[k]);
                    if (!copy.persistent) {
                        copy.expiresAtMs = copy.expiresAtMs + delta;
                    }
                    extended.push(copy);
                }
                toasts = extended;
            }
            _lastExpireCheckMs = ts;
            return false;
        }
        _lastExpireCheckMs = ts;
        const next = [];
        let changed = false;
        for (let i = 0; i < toasts.length; i++) {
            if (toasts[i].persistent || toasts[i].expiresAtMs > ts) {
                next.push(toasts[i]);
            } else {
                changed = true;
            }
        }
        if (changed) {
            toasts = next;
        }
        if (toasts.length === 0) {
            _lastExpireCheckMs = 0;
        }
        return changed;
    }
}
