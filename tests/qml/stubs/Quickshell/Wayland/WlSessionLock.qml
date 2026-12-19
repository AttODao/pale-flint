import QtQuick

// Minimal stub matching Quickshell's WlSessionLock API:
// deliberately omits unlock() because real WlSessionLock unlocks declaratively via locked = false.
QtObject {
    property bool locked: false
    property Component surface: null
}
