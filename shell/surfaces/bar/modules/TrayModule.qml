pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell.Services.SystemTray
import "../../../core"

Row {
    id: root

    property var bar: null
    readonly property bool moduleVisible: trayRepeater.count > 0
    readonly property int _hitH: bar ? Math.max(Theme.touchTargetMin, Number(bar.barBaseHeight || bar.implicitHeight || 0)) : Theme.touchTargetMin

    spacing: 4
    height: _hitH

    Repeater {
        id: trayRepeater
        model: SystemTray.items
        delegate: Item {
            id: trayDelegate
            required property SystemTrayItem modelData
            width: Math.max(Theme.touchTargetMin, 24)
            height: root._hitH
            anchors.verticalCenter: parent.verticalCenter

            Image {
                anchors.centerIn: parent
                width: 16
                height: 16
                source: trayDelegate.modelData.icon || ""
                fillMode: Image.PreserveAspectFit
                smooth: true
                visible: status === Image.Ready
            }

            TapHandler {
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: trayDelegate.modelData.activate()
            }

            TapHandler {
                acceptedButtons: Qt.RightButton
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: function(eventPoint) {
                    if (trayDelegate.modelData.hasMenu && root.bar) {
                        const pos = trayDelegate.mapToItem(null, eventPoint.position.x, eventPoint.position.y);
                        trayDelegate.modelData.display(root.bar, pos.x, root.bar.barAtBottom ? 0 : (root.bar.barBaseHeight || root.bar.implicitHeight));
                    } else {
                        trayDelegate.modelData.secondaryActivate();
                    }
                }
            }
        }
    }
}
