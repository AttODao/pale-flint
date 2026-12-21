pragma Singleton
import QtQuick

QtObject {
    property bool available: false
    property int state: 0

    signal authMessage(string message, bool error, bool responseRequired, bool echoResponse)
    signal authFailure(string message)
    signal readyToLaunch()
    signal launched()
    signal error(string err)

    function createSession(user) {}
    function cancelSession() {}
    function respond(value) {}
    function launch(cmd, env, clearEnv) {}
}
