pragma Singleton
import QtQuick

QtObject {
    property var applications: ({ values: [] })
    function byId(key) { return null; }
    function heuristicLookup(key) { return null; }
}
