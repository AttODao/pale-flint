pragma Singleton
import QtQuick

QtObject {
    property int processId: 0
    function env(name) {
        return "";
    }
    function iconPath(icon, fallback) {
        return icon ? ("image://icon/" + icon) : "";
    }
}
