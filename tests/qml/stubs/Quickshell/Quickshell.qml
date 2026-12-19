pragma Singleton
import QtQuick

QtObject {
    function env(name) {
        return "";
    }
    function iconPath(icon, fallback) {
        return icon ? ("image://icon/" + icon) : "";
    }
}
