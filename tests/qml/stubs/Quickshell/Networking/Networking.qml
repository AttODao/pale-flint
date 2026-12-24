pragma Singleton
import QtQuick

QtObject {
    property bool wifiEnabled: true
    property bool wifiHardwareEnabled: true
    property var devices: ({ values: [] })
}
