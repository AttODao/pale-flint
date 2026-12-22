pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../components"

// Category 3: Network & VPN (full-height Wi-Fi with top-pinned WPA prompt,
// Bluetooth with unnamed-device toggle & peripheral battery readout, Tailscale).
Column {
    id: root

    property var ctx: ({})
    property string highlightItemId: ""

    readonly property var networkSvc: (ctx && ctx.networkService) ? ctx.networkService : null
    readonly property var bluetoothSvc: (ctx && ctx.bluetoothService) ? ctx.bluetoothService : null
    readonly property var tailscaleSvc: (ctx && ctx.tailscaleService) ? ctx.tailscaleService : null
    readonly property var powerSvc: (ctx && ctx.powerService) ? ctx.powerService : null
    readonly property var oskAutoSvc: (ctx && ctx.oskAutoService) ? ctx.oskAutoService : null

    readonly property bool tailscaleSectionVisible: {
        const cfgEnabled = !(Config.integrations && Config.integrations.tailscale && Config.integrations.tailscale.enabled === false);
        return cfgEnabled || !!(root.tailscaleSvc && root.tailscaleSvc.available);
    }

    spacing: 16

    // Wi-Fi section
    SettingSection {
        width: parent.width
        title: "WI-FI"

        SettingRow {
            label: "Wi-Fi 無線"
            description: root.networkSvc ? String(root.networkSvc.subtitle || "") : "利用不可"
            highlighted: root.highlightItemId === "network.wifi"

            SettingToggle {
                enabledToggle: !!(root.networkSvc && root.networkSvc.hasWifi)
                checked: !!(root.networkSvc && root.networkSvc.wifiEnabled)
                onToggled: function(nextOn) {
                    if (root.networkSvc) root.networkSvc.setWifiEnabled(nextOn);
                }
            }
        }

        WifiDrawer {
            width: parent.width
            height: implicitHeight
            clip: true
            networkService: root.networkSvc
            oskAutoService: root.oskAutoSvc
            showHeader: true
            fillHeight: false
            listMaxHeight: 2000
        }
    }

    // Bluetooth section
    SettingSection {
        width: parent.width
        title: "BLUETOOTH"

        SettingRow {
            label: "Bluetooth"
            description: root.bluetoothSvc ? String(root.bluetoothSvc.subtitle || "") : "利用不可"
            highlighted: root.highlightItemId === "network.bluetooth"

            SettingToggle {
                enabledToggle: !!(root.bluetoothSvc && root.bluetoothSvc.available)
                checked: !!(root.bluetoothSvc && root.bluetoothSvc.enabled)
                onToggled: function(nextOn) {
                    if (root.bluetoothSvc) root.bluetoothSvc.setEnabled(nextOn);
                }
            }
        }

        SettingRow {
            label: "名前なしデバイスを表示"
            description: "広告名の無い周辺機器 (MAC のみ) も一覧に表示します"
            highlighted: root.highlightItemId === "network.bluetoothUnnamed"

            SettingToggle {
                enabledToggle: !!root.bluetoothSvc
                checked: !!(root.bluetoothSvc && root.bluetoothSvc.showUnnamedDevices)
                onToggled: function(nextOn) {
                    if (root.bluetoothSvc) root.bluetoothSvc.showUnnamedDevices = nextOn;
                }
            }
        }

        PeripheralBatteryStrip {
            width: parent.width
            powerService: root.powerSvc
            active: true
        }

        BluetoothDrawer {
            width: parent.width
            height: implicitHeight
            clip: true
            bluetoothService: root.bluetoothSvc
            showHeader: true
            fillHeight: false
            listMaxHeight: 2000
        }
    }

    // Tailscale VPN section
    SettingSection {
        visible: root.tailscaleSectionVisible
        width: parent.width
        title: "TAILSCALE VPN"
        badgeText: (root.tailscaleSvc && root.tailscaleSvc.connected) ? "CONNECTED" : ""
        badgeAmber: !!(root.tailscaleSvc && root.tailscaleSvc.connected)

        TailscaleDrawer {
            width: parent.width
            height: implicitHeight
            clip: true
            tailscaleService: root.tailscaleSvc
            fillHeight: false
            listMaxHeight: 2000
        }
    }
}
