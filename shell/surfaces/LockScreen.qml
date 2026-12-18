pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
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
    readonly property string avatarPath: (Config.lockScreen && Config.lockScreen.avatarPath)
        ? String(Config.lockScreen.avatarPath)
        : ""
    readonly property bool useBlurredDesktop: !!(Config.lockScreen && Config.lockScreen.blurredDesktop === true)
        && Profile.blurEnabled
        && !Profile.isTablet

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

                    // Optional PC-only static desktop snapshot + frosted blur backdrop.
                    ScreencopyView {
                        id: desktopSnapshot
                        anchors.fill: parent
                        captureSource: root.useBlurredDesktop ? lockSurface.screen : null
                        live: false
                        visible: false
                    }

                    MultiEffect {
                        anchors.fill: parent
                        source: desktopSnapshot
                        blurEnabled: true
                        blur: 0.72
                        blurMax: 48
                        visible: root.useBlurredDesktop
                    }

                    Rectangle {
                        anchors.fill: parent
                        visible: root.useBlurredDesktop
                        color: Qt.rgba(14 / 255, 14 / 255, 16 / 255, 0.55)
                    }

                    // Subtle Monochrome + #211E55 horizon wash (matching pale-flint-v2.html)
                    Rectangle {
                        anchors.fill: parent
                        visible: !root.useBlurredDesktop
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

                                UserAvatar {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    avatarPath: root.avatarPath
                                    username: pamAuth.username
                                    homeDir: Quickshell.env("HOME") || Config.homeDir
                                    avatarSize: 68
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: pamAuth.username
                                    color: Theme.inkHi
                                    font.family: Theme.fontSans
                                    font.pixelSize: 17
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
                                    font.pixelSize: 13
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
