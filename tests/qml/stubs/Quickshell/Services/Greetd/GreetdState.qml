pragma Singleton
import QtQuick

QtObject {
    enum State {
        Inactive = 0,
        Authenticating = 1,
        ReadyToLaunch = 2,
        Launching = 3
    }
}
