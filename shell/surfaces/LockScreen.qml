pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/LockScreenModel.js" as LockScreenModel
import "../components"
import "../services"

// Wayland ext-session-lock-v1 lock screen with login-pin PAM support.
// Adapts between tactile PinKeypad (tablet) and compact monochrome pill input (PC).
Scope {
    id: root

    property var mprisService: null
    property var notificationService: null
    property bool locked: false
    readonly property string avatarPath: (Config.lockScreen && Config.lockScreen.avatarPath)
        ? String(Config.lockScreen.avatarPath)
        : ""
    readonly property bool useBlurredDesktop: !!(Config.lockScreen && Config.lockScreen.blurredDesktop === true)
        && Profile.blurEnabled
        && !Profile.isTablet
    readonly property bool showMedia: !Config.lockScreen || Config.lockScreen.showMedia !== false
    readonly property bool showNotifications: !Config.lockScreen || Config.lockScreen.showNotifications !== false
    readonly property bool hideNotificationContent: !Config.lockScreen || Config.lockScreen.hideNotificationContent !== false
    readonly property bool hasMediaCard: root.showMedia && !!(root.mprisService && root.mprisService.hasPlayer)
    readonly property bool showAndroidBadge: !Config.tablet || !Config.tablet.droidloom || Config.tablet.droidloom.showAndroidBadge !== false
    readonly property var notificationSummary: (root.showNotifications
        && root.notificationService
        && ListUtil.isListLike(root.notificationService.history)
        && root.notificationService.history.length > 0)
        ? LockScreenModel.summarizeNotifications(ListUtil.toArray(root.notificationService.history), {
            maxItems: 3,
            hideContent: root.hideNotificationContent
        })
        : ({ totalCount: 0, overflowCount: 0, items: [] })
    readonly property bool hasNotificationCard: notificationSummary.totalCount > 0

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
        lockReleased();
    }

    PamAuthService {
        id: pamAuth
        onUnlocked: root.unlock()
    }

    WlSessionLock {
        id: sessionLock
        objectName: "sessionLock"
        locked: root.locked

        surface: Component {
            WlSessionLockSurface {
                id: lockSurface
                color: Theme.canvas

                Item {
                    id: lockRootItem
                    objectName: "lockRootItem"
                    anchors.fill: parent
                    focus: true

                    readonly property bool showTouchKeyboard: Profile.isTablet && pamAuth.mode !== "pin"
                    readonly property int touchKeyboardBottomMargin: 16 + Profile.navBarHeight
                    readonly property real keyboardReserve: lockRootItem.showTouchKeyboard
                        ? (lockTouchKeyboard.height + lockRootItem.touchKeyboardBottomMargin + 16)
                        : 0
                    readonly property real authVerticalOffset: {
                        if (!lockRootItem.showTouchKeyboard) return 0;
                        const halfShift = -Math.round(lockRootItem.keyboardReserve / 2);
                        const maxBottom = lockRootItem.height - lockRootItem.keyboardReserve;
                        const clampedForBottom = maxBottom - (lockRootItem.height / 2 + lockAuthColumn.height / 2);
                        return Math.min(halfShift, clampedForBottom);
                    }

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
                        id: lockAuthColumn
                        objectName: "authColumn"
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: lockRootItem.authVerticalOffset
                        spacing: 24

                        ClockHero {
                            anchors.horizontalCenter: parent.horizontalCenter
                        }

                        Grid {
                            id: lockMainGrid
                            objectName: "lockMainGrid"
                            anchors.horizontalCenter: parent.horizontalCenter
                            columns: (lockRootItem.width >= 900 && (root.hasMediaCard || root.hasNotificationCard)) ? 2 : 1
                            columnSpacing: 28
                            rowSpacing: 16
                            verticalItemAlignment: Grid.AlignVCenter
                            horizontalItemAlignment: Grid.AlignHCenter

                            Surface {
                                objectName: "lockAuthCard"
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
                                        objectName: "lockPinKeypad"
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

                            // Companion column for MPRIS Media Card & Privacy-Aware Notification Summary
                            Column {
                                objectName: "lockCompanionColumn"
                                visible: root.hasMediaCard || root.hasNotificationCard
                                width: 368
                                spacing: 12

                                // MPRIS Media Card
                                Surface {
                                    objectName: "lockMediaCard"
                                    visible: root.hasMediaCard
                                    width: parent.width
                                    implicitHeight: lockMediaCol.implicitHeight + 28
                                    height: lockMediaCol.implicitHeight + 28
                                    radius: Theme.radiusLg
                                    elevation: "panel"

                                    Column {
                                        id: lockMediaCol
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.margins: 14
                                        spacing: 12

                                        Row {
                                            width: parent.width
                                            spacing: 12

                                            Rectangle {
                                                width: 44
                                                height: 44
                                                radius: 12
                                                color: Theme.accent
                                                clip: true

                                                Image {
                                                    anchors.fill: parent
                                                    source: (root.mprisService && root.mprisService.trackArtUrl) ? String(root.mprisService.trackArtUrl) : ""
                                                    fillMode: Image.PreserveAspectCrop
                                                    asynchronous: true
                                                    visible: status === Image.Ready
                                                }

                                                Text {
                                                    anchors.centerIn: parent
                                                    visible: !(root.mprisService && root.mprisService.trackArtUrl && String(root.mprisService.trackArtUrl).length > 0)
                                                    text: "󰎈"
                                                    color: Theme.accentFg
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 18
                                                }
                                            }

                                            Column {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: Math.max(80, parent.width - 56)
                                                spacing: 2

                                                Text {
                                                    width: parent.width
                                                    text: (root.mprisService && root.mprisService.trackTitle && String(root.mprisService.trackTitle).length > 0)
                                                        ? String(root.mprisService.trackTitle)
                                                        : ((root.mprisService && root.mprisService.identity) ? String(root.mprisService.identity) : "Now Playing")
                                                    color: Theme.inkHi
                                                    font.family: Theme.fontSans
                                                    font.pixelSize: 14
                                                    font.weight: Font.DemiBold
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    width: parent.width
                                                    visible: text.length > 0
                                                    text: root.mprisService
                                                        ? String(root.mprisService.trackArtist || root.mprisService.trackAlbum || "")
                                                        : ""
                                                    color: Theme.inkMuted
                                                    font.family: Theme.fontSans
                                                    font.pixelSize: 12
                                                    elide: Text.ElideRight
                                                }
                                            }
                                        }

                                        Row {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            spacing: 10

                                            IconButton {
                                                objectName: "lockMediaPrev"
                                                iconText: "󰒮"
                                                variant: "tonal"
                                                buttonSize: Profile.isTablet ? 44 : 36
                                                accessibleLabel: "Previous track"
                                                onClicked: { if (root.mprisService) root.mprisService.previous(); }
                                            }

                                            IconButton {
                                                objectName: "lockMediaPlayPause"
                                                iconText: (root.mprisService && root.mprisService.isPlaying) ? "󰏤" : "󰐊"
                                                variant: "accent"
                                                buttonSize: Profile.isTablet ? 44 : 36
                                                accessibleLabel: "Play or pause"
                                                onClicked: { if (root.mprisService) root.mprisService.togglePlaying(); }
                                            }

                                            IconButton {
                                                objectName: "lockMediaNext"
                                                iconText: "󰒭"
                                                variant: "tonal"
                                                buttonSize: Profile.isTablet ? 44 : 36
                                                accessibleLabel: "Next track"
                                                onClicked: { if (root.mprisService) root.mprisService.next(); }
                                            }
                                        }
                                    }
                                }

                                // Privacy-Aware Notification Summary Stack
                                Surface {
                                    objectName: "lockNotifCard"
                                    visible: root.hasNotificationCard
                                    width: parent.width
                                    implicitHeight: lockNotifCol.implicitHeight + 24
                                    height: lockNotifCol.implicitHeight + 24
                                    radius: Theme.radiusLg
                                    elevation: "panel"

                                    Column {
                                        id: lockNotifCol
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.margins: 12
                                        spacing: 8

                                        Item {
                                            width: parent.width
                                            height: 20

                                            Row {
                                                anchors.left: parent.left
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 6

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: "󰂚"
                                                    color: Theme.inkMuted
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 13
                                                }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: "Notifications"
                                                    color: Theme.inkMuted
                                                    font.family: Theme.fontSans
                                                    font.pixelSize: 12
                                                    font.weight: Font.DemiBold
                                                }
                                            }

                                            Rectangle {
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: Math.max(22, notifCountLabel.implicitWidth + 10)
                                                height: 18
                                                radius: 9
                                                color: Theme.accent

                                                Text {
                                                    id: notifCountLabel
                                                    anchors.centerIn: parent
                                                    text: String(root.notificationSummary.totalCount)
                                                    color: Theme.accentFg
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 11
                                                    font.weight: Font.DemiBold
                                                }
                                            }
                                        }

                                        Repeater {
                                            model: root.notificationSummary.items

                                            delegate: Rectangle {
                                                id: lockNotifRow
                                                required property var modelData
                                                width: lockNotifCol.width
                                                implicitHeight: lockNotifRowCol.implicitHeight + 14
                                                height: lockNotifRowCol.implicitHeight + 14
                                                radius: Theme.radiusSm
                                                color: Theme.surfaceTonal
                                                border.width: 1
                                                border.color: Theme.hairline

                                                Column {
                                                    id: lockNotifRowCol
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    anchors.top: parent.top
                                                    anchors.leftMargin: 10
                                                    anchors.rightMargin: 10
                                                    anchors.topMargin: 7
                                                    spacing: 2

                                                    Item {
                                                        width: parent.width
                                                        height: 16

                                                        Row {
                                                            anchors.left: parent.left
                                                            anchors.right: notifTimeText.left
                                                            anchors.rightMargin: 8
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            spacing: 5

                                                            Text {
                                                                visible: root.showAndroidBadge && !!lockNotifRow.modelData.isAndroid
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                text: "󰀲"
                                                                color: Theme.inkMuted
                                                                font.family: Theme.fontMono
                                                                font.pixelSize: 12
                                                            }

                                                            Text {
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                width: parent.width - ((root.showAndroidBadge && lockNotifRow.modelData.isAndroid) ? 17 : 0)
                                                                text: String(lockNotifRow.modelData.appName || "Notification")
                                                                color: Theme.inkHi
                                                                font.family: Theme.fontSans
                                                                font.pixelSize: 12
                                                                font.weight: Font.DemiBold
                                                                elide: Text.ElideRight
                                                            }
                                                        }

                                                        Text {
                                                            id: notifTimeText
                                                            anchors.right: parent.right
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            text: String(lockNotifRow.modelData.timestampText || "")
                                                            color: Theme.inkMuted
                                                            font.family: Theme.fontMono
                                                            font.pixelSize: 11
                                                        }
                                                    }

                                                    Text {
                                                        width: parent.width
                                                        text: String(lockNotifRow.modelData.summary || "Notification")
                                                        color: root.hideNotificationContent ? Theme.inkMuted : Theme.ink
                                                        font.family: Theme.fontSans
                                                        font.pixelSize: 12
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        visible: !root.hideNotificationContent && String(lockNotifRow.modelData.body || "").length > 0
                                                        width: parent.width
                                                        text: String(lockNotifRow.modelData.body || "")
                                                        color: Theme.inkMuted
                                                        font.family: Theme.fontSans
                                                        font.pixelSize: 11
                                                        elide: Text.ElideRight
                                                    }
                                                }
                                            }
                                        }

                                        Text {
                                            visible: root.notificationSummary.overflowCount > 0
                                            width: parent.width
                                            horizontalAlignment: Text.AlignRight
                                            text: "+" + root.notificationSummary.overflowCount + " more"
                                            color: Theme.inkMuted
                                            font.family: Theme.fontSans
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                        }
                                    }
                                }
                            }
                        }
                    }

                    TouchKeyboard {
                        id: lockTouchKeyboard
                        objectName: "touchKeyboard"
                        visible: lockRootItem.showTouchKeyboard
                        busy: pamAuth.busy
                        width: Math.min(lockTouchKeyboard.maxBoardWidth, Math.max(300, parent.width - 32))
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: lockRootItem.touchKeyboardBottomMargin
                        onKeyPressed: function(ch) { pamAuth.appendChar(ch); }
                        onBackspacePressed: pamAuth.backspace()
                        onSubmitPressed: pamAuth.submit()
                    }

                    PowerActions {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.rightMargin: 24
                        anchors.bottomMargin: (lockRootItem.showTouchKeyboard && lockRootItem.width < 1160)
                            ? (lockTouchKeyboard.height + lockRootItem.touchKeyboardBottomMargin + 14)
                            : (22 + Profile.navBarHeight)
                    }
                }
            }
        }
    }
}
