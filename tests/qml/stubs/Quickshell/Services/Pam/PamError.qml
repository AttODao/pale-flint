pragma Singleton
import QtQuick

QtObject {
    function toString(err) {
        return "PAM error " + String(err);
    }
}
