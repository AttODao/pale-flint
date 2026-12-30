// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"

// Touch-forgiving TapHandler that commits at the initially pressed control even
// when a finger slips slightly (or off-bounds on stationary controls) before
// lifting, while preserving long-press, Flickable scrolling, and drag gestures.
TapHandler {
    id: handler

    // Set true when placed inside a scrollable Flickable/ListView/GridView so
    // drags larger than dragThreshold yield cleanly to scrolling.
    property bool insideFlickable: false
    // Set true for keypads/keyboards where touch-down should fire immediately.
    property bool triggerOnPress: false
    // Optional explicit drag threshold override (<=0 uses tablet-tuned default).
    property int customDragThreshold: 0

    property bool _armed: false
    property bool _longFired: false

    signal activated(var eventPoint)

    gesturePolicy: insideFlickable ? TapHandler.DragThreshold : TapHandler.ReleaseWithinBounds
    dragThreshold: customDragThreshold > 0
        ? customDragThreshold
        : (insideFlickable ? (Profile.isTablet ? 20 : 10) : 10)
    grabPermissions: insideFlickable
        ? PointerHandler.ApprovesTakeOverByAnything
        : PointerHandler.TakeOverForbidden

    onEnabledChanged: {
        if (!enabled) {
            _armed = false;
            _longFired = false;
        }
    }

    onLongPressed: {
        _longFired = true;
        _armed = false;
    }

    onTapped: function(eventPoint) {
        // DragThreshold mode uses a passive grab (GrabPassive/UngrabPassive), so
        // commit via onTapped which respects our widened tablet dragThreshold
        // while yielding cleanly to Flickable scrolling.
        if (insideFlickable && !triggerOnPress && enabled && !_longFired) {
            handler.activated(eventPoint);
        }
    }

    onGrabChanged: function(transition, point) {
        if (insideFlickable && !triggerOnPress) {
            if (transition === PointerDevice.GrabPassive) {
                _longFired = false;
            } else if (transition === PointerDevice.CancelGrabPassive) {
                _longFired = false;
            }
            return;
        }
        if (transition === PointerDevice.GrabExclusive) {
            if (!enabled) return;
            _longFired = false;
            if (triggerOnPress) {
                _armed = false;
                handler.activated(point);
            } else {
                _armed = true;
            }
        } else if (transition === PointerDevice.UngrabExclusive) {
            const shouldFire = _armed && !_longFired && enabled;
            _armed = false;
            _longFired = false;
            if (shouldFire) {
                handler.activated(point);
            }
        } else if (transition === PointerDevice.CancelGrabExclusive) {
            _armed = false;
            _longFired = false;
        }
    }
}
