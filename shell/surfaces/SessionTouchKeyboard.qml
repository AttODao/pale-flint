// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../components"

// Built-in session TouchKeyboard fallback overlay for tablet users when futaba
// is not loaded (or tablet.osk.backend == "builtin"). Uses WlrKeyboardFocus.None
// so focus remains inside Launcher / WifiDrawer / QuickNotePanel / SettingsView.
PanelWindow {
    id: root

    property var oskAutoService: null

    readonly property bool keyboardVisible: !!(oskAutoService && oskAutoService.showBuiltinKeyboard)
    visible: keyboardVisible

    anchors {
        bottom: true
        left: true
        right: true
    }

    implicitHeight: kbContainer.implicitHeight + 12 + Profile.navBarHeight
    exclusiveZone: 0
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "pale-flint-osk-builtin"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    mask: Region {
        item: kbContainer
    }

    Item {
        id: kbContainer
        objectName: "sessionTouchKeyboardContainer"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12 + Profile.navBarHeight
        width: Math.min(touchKb.maxBoardWidth, Math.max(300, parent.width - 24))
        implicitHeight: kbHeader.height + 4 + touchKb.implicitHeight
        height: implicitHeight

        ChamferSurface {
            id: kbHeader
            anchors.right: parent.right
            anchors.top: parent.top
            width: headerRow.implicitWidth + 16
            height: Profile.isTablet ? 36 : 30
            chamferTL: true
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferSm
            fillColor: Theme.flintBase
            borderColor: Theme.hairlineOuter
            borderWidth: Theme.borderWidth

            Row {
                id: headerRow
                anchors.centerIn: parent
                spacing: 8

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "OSK // BUILT-IN"
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.Bold
                    font.letterSpacing: 1.0
                }

                IconButton {
                    objectName: "sessionTouchKeyboardDismiss"
                    anchors.verticalCenter: parent.verticalCenter
                    iconText: "▾"
                    variant: "ghost"
                    buttonSize: Profile.isTablet ? 32 : 24
                    accessibleLabel: "Hide keyboard"
                    onClicked: {
                        if (root.oskAutoService && typeof root.oskAutoService.requestOskCommand === "function") {
                            root.oskAutoService.requestOskCommand("hide");
                        }
                    }
                }
            }
        }

        TouchKeyboard {
            id: touchKb
            objectName: "sessionTouchKeyboard"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            visible: root.keyboardVisible
            onKeyPressed: function(ch) {
                if (root.oskAutoService && typeof root.oskAutoService.sendBuiltinKey === "function") {
                    root.oskAutoService.sendBuiltinKey(ch);
                }
            }
            onBackspacePressed: {
                if (root.oskAutoService && typeof root.oskAutoService.sendBuiltinBackspace === "function") {
                    root.oskAutoService.sendBuiltinBackspace();
                }
            }
            onSubmitPressed: {
                if (root.oskAutoService && typeof root.oskAutoService.sendBuiltinSubmit === "function") {
                    root.oskAutoService.sendBuiltinSubmit();
                }
            }
        }
    }
}
