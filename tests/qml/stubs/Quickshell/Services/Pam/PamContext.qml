import QtQuick

QtObject {
    property string config: ""
    property string user: ""
    property bool active: false
    property string message: ""
    property bool messageIsError: false
    property bool responseRequired: false
    property bool responseVisible: false

    signal pamMessage()
    signal completed(int result)
    signal error(int err)

    function start() {
        active = true;
        return true;
    }

    function abort() {
        active = false;
    }

    function respond(value) {
        return true;
    }
}
