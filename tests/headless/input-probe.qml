// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Window

Window {
    id: win
    visible: true
    width: 960
    height: 640
    title: "pale-flint-input-probe"
    color: "#1b365d"

    function emitEvent(obj) {
        obj.ts = Date.now();
        obj.winWidth = win.width;
        obj.winHeight = win.height;
        console.warn("INPUT_PROBE_JSON:" + JSON.stringify(obj));
    }

    Component.onCompleted: {
        emitEvent({ event: "ready", title: win.title });
    }

    onWidthChanged: emitEvent({ event: "resize" })
    onHeightChanged: emitEvent({ event: "resize" })

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true

        Keys.onPressed: function(ev) {
            win.emitEvent({
                event: "key_press",
                key: ev.key,
                text: ev.text || "",
                modifiers: ev.modifiers
            });
        }

        Keys.onReleased: function(ev) {
            win.emitEvent({
                event: "key_release",
                key: ev.key,
                text: ev.text || "",
                modifiers: ev.modifiers
            });
        }

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width - 40, 420)
            height: 120
            radius: 12
            color: "#2b5288"
            border.color: "#8ab4f8"
            border.width: 2

            Text {
                anchors.centerIn: parent
                text: "pale-flint-input-probe (" + win.width + "x" + win.height + ")"
                color: "#f0f6fc"
                font.pixelSize: 20
            }
        }

        // Bottom-edge visual marker band for Game Mode passthrough verification
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 36
            color: "#2e7d32"

            Text {
                anchors.centerIn: parent
                text: "BOTTOM EDGE HIT ZONE"
                color: "#ffffff"
                font.pixelSize: 14
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: function(mouse) {
                keyScope.forceActiveFocus();
                win.emitEvent({
                    event: "pointer_press",
                    x: Math.round(mouse.x * 10) / 10,
                    y: Math.round(mouse.y * 10) / 10,
                    button: mouse.button
                });
            }
            onReleased: function(mouse) {
                win.emitEvent({
                    event: "pointer_release",
                    x: Math.round(mouse.x * 10) / 10,
                    y: Math.round(mouse.y * 10) / 10,
                    button: mouse.button
                });
            }
        }
    }
}
