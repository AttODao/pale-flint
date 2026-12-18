pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../components"
import "../services"

// Wayland ext-session-lock-v1 lock screen with login-pin PAM support.
// Adapts between tactile PinKeypad (tablet) and compact monochrome pill input (PC).
Scope {
    id: root

    property bool locked: false
    property string avatarPath: {
        if (Config.lockScreen && Config.lockScreen.avatarPath) {
            return String(Config.lockScreen.avatarPath);
        }
        const home = Quickshell.env("HOME") || "";
        return home ? (home + "/.face") : "";
    }

    signal lockEngaged()
    signal lockReleased()

    function lock() {
        if (locked) return;
        locked = true;
        pamAuth.beginSession();
        lockEngaged();
    }

    function unlock() {
        if (!locked) return;
        locked = false;
        pamAuth.endSession();
        sessionLock.unlock();
        lockReleased();
    }

    PamAuthService {
        id: pamAuth
        onUnlocked: root.unlock()
    }

    WlSessionLock {
        id: sessionLock
        locked: root.locked

        surface: Component {
            WlSessionLockSurface {
                id: lockSurface
                color: Theme.canvas

                Item {
                    anchors.fill: parent
                    focus: true

                    Keys.onPressed: function(event) {
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            pamAuth.submit();
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Backspace) {
                            pamAuth.backspace();
                            event.accepted = true;
                        } else if (pamAuth.mode === "pin" && event.text && event.text.length === 1 && !event.modifiers) {
                            const ch = event.text;
                            if (ch >= "0" && ch <= "9") {
                                pamAuth.appendChar(ch);
                                event.accepted = true;
                            }
                        }
                    }

                    // Subtle Monochrome + #211E55 horizon wash (matching pale-flint-v2.html)
                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Theme.canvas }
                            GradientStop { position: 0.65; color: Theme.canvas }
                            GradientStop { position: 1.0; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, Theme.isLight ? 0.14 : 0.28) }
                        }
                    }

                    Column {
                        anchors.centerIn: parent
                        spacing: 26

                        ClockHero {
                            anchors.horizontalCenter: parent.horizontalCenter
                        }

                        Surface {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 368
                            height: cardCol.implicitHeight + 52
                            radius: 28
                            elevation: "panel"

                            Column {
                                id: cardCol
                                anchors.centerIn: parent
                                width: parent.width - 48
                                spacing: 16

                                // User avatar (~/.face with "A" monochrome/accent fallback)
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 68
                                    height: 68
                                    radius: 34
                                    color: Theme.accent
                                    clip: true

                                    Image {
                                        id: faceImg
                                        anchors.fill: parent
                                        source: root.avatarPath ? ("file://" + root.avatarPath) : ""
                                        fillMode: Image.PreserveAspectCrop
                                        visible: status === Image.Ready
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        visible: !faceImg.visible
                                        text: pamAuth.username.length > 0 ? pamAuth.username.charAt(0).toUpperCase() : "A"
                                        color: Theme.accentFg
                                        font.family: Theme.fontSans
                                        font.pixelSize: 24
                                        font.weight: Font.Medium
                                    }
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: pamAuth.username
                                    color: Theme.inkHi
                                    font.family: Theme.fontSans
                                    font.pixelSize: 16.5
                                    font.weight: Font.DemiBold
                                }

                                PinKeypad {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    inputText: pamAuth.inputText
                                    keypadVisible: pamAuth.mode === "pin"
                                    passwordVisible: pamAuth.responseVisible
                                    busy: pamAuth.busy
                                    placeholderText: pamAuth.promptMessage || "PIN / Password"
                                    onDigitPressed: function(d) { pamAuth.appendChar(d); }
                                    onBackspacePressed: pamAuth.backspace()
                                    onSubmitPressed: pamAuth.submit()
                                    onInputEdited: function(t) { pamAuth.setInput(t); }
                                    onModeToggled: pamAuth.toggleMode()
                                }

                                Text {
                                    visible: pamAuth.errorMessage.length > 0
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WordWrap
                                    text: pamAuth.errorMessage
                                    color: Theme.danger
                                    font.family: Theme.fontSans
                                    font.pixelSize: 12.5
                                    font.weight: Font.Medium
                                }

                                Text {
                                    visible: pamAuth.errorMessage.length === 0 && pamAuth.infoMessage.length > 0
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WordWrap
                                    text: pamAuth.infoMessage
                                    color: Theme.inkMuted
                                    font.family: Theme.fontSans
                                    font.pixelSize: 12
                                }
                            }
                        }
                    }

                    PowerActions {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.rightMargin: 24
                        anchors.bottomMargin: 22 + Profile.navBarHeight
                    }
                }
            }
        }
    }
}
