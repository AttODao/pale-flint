pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/LockScreenModel.js" as LockScreenModel
import "../core/ClockCalendarModel.js" as ClockCal
import "../core/Strings.js" as Strings
import "../core/WallpaperModel.js" as WallpaperModel
import "../components"
import "../services"

// Wayland ext-session-lock-v1 lock screen with login-pin PAM support.
// Adapts between tactile chamfered PinKeypad (tablet) and mineral password input (PC).
Scope {
    id: root

    property var mprisService: null
    property var notificationService: null
    property var clockCalendarService: null
    property bool locked: false
    property bool dpmsOff: false
    property bool powerMenuOpen: false
    property string powerConfirmAction: ""
    property string pendingPowerAction: ""
    readonly property bool twoStageConfig: !Config.lockScreen || Config.lockScreen.twoStage !== false
    readonly property bool twoStageEnabled: Profile.isTablet && twoStageConfig
    property string stage: LockScreenModel.initialStage(Profile.isTablet, twoStageConfig)
    readonly property string avatarPath: (Config.lockScreen && Config.lockScreen.avatarPath)
        ? String(Config.lockScreen.avatarPath)
        : ""
    readonly property bool useBlurredDesktop: !Theme.isMineral
        && !!(Config.lockScreen && Config.lockScreen.blurredDesktop === true)
        && Profile.blurEnabled
        && !Profile.isTablet
    readonly property string wallpaperPath: (Config.wallpaper && Config.wallpaper.mode === "builtin" && Config.wallpaper.path)
        ? WallpaperModel.normalizeLocalPath(Config.wallpaper.path, Config.homeDir)
        : ""
    readonly property string wallpaperSource: (Config.wallpaper && Config.wallpaper.mode === "builtin" && Config.wallpaper.path)
        ? WallpaperModel.toImageSourceUrl(Config.wallpaper.path, Config.homeDir)
        : ""
    readonly property bool useWallpaperBackdrop: root.wallpaperSource.length > 0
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
    readonly property var ringingAlarm: root.clockCalendarService ? root.clockCalendarService.ringingAlarm : null
    readonly property var expiredTimer: root.clockCalendarService ? root.clockCalendarService.expiredTimer : null
    readonly property bool hasRingingAlert: !!(root.ringingAlarm || root.expiredTimer)
    readonly property var nextAlarm: root.clockCalendarService ? root.clockCalendarService.nextAlarm : null
    readonly property var shortestTimer: root.clockCalendarService ? root.clockCalendarService.shortestActiveTimer : null
    readonly property bool focusActive: !!(root.clockCalendarService && root.clockCalendarService.focusActive)
    readonly property var nextCalendarEvent: {
        if (!root.clockCalendarService) return null;
        if (root.clockCalendarService.imminentEvent) return root.clockCalendarService.imminentEvent;
        const list = ListUtil.toArray(root.clockCalendarService.events);
        const nowSec = Math.floor(Date.now() / 1000);
        let best = null;
        for (let i = 0; i < list.length; i++) {
            const ev = list[i];
            if (!ev || ev.isHoliday || ev.allDay) continue;
            const sUtc = Number(ev.startUtc || 0);
            if (sUtc > nowSec - 60 && sUtc <= nowSec + 86400) {
                if (!best || sUtc < Number(best.startUtc || 0)) {
                    best = ev;
                }
            }
        }
        return best;
    }
    readonly property bool hasClockHud: !!(root.nextAlarm || root.shortestTimer || root.focusActive || root.nextCalendarEvent)

    signal lockEngaged()
    signal lockReleased()
    signal userInteracted()

    onTwoStageEnabledChanged: {
        if (!twoStageEnabled) {
            stage = "auth";
            authIdleTimer.stop();
        } else {
            _syncIdleTimer();
        }
    }

    onPowerMenuOpenChanged: {
        if (powerMenuOpen) {
            authIdleTimer.stop();
        } else {
            powerConfirmAction = "";
            powerConfirmTimer.stop();
            _syncIdleTimer();
        }
    }

    function _syncIdleTimer() {
        if (locked && twoStageEnabled && stage === "auth" && !powerMenuOpen) {
            authIdleTimer.restart();
        } else {
            authIdleTimer.stop();
        }
    }

    function resetAuthIdleTimer() {
        _syncIdleTimer();
    }

    function handleStageEvent(eventName) {
        const next = LockScreenModel.nextStageOnEvent(stage, eventName, Profile.isTablet, twoStageConfig);
        stage = next;
        _syncIdleTimer();
        return next;
    }

    function prepareForNotificationPeek() {
        if (locked && twoStageEnabled) {
            stage = "cover";
            authIdleTimer.stop();
        }
    }

    function revealAuth() {
        root.userInteracted();
        return handleStageEvent("tap");
    }

    function returnToCover() {
        return handleStageEvent("cancel");
    }

    function _handleBeforeKey(event) {
        const isModifier = event && (
            event.key === Qt.Key_Shift
            || event.key === Qt.Key_Control
            || event.key === Qt.Key_Alt
            || event.key === Qt.Key_Meta
        );
        if (!isModifier && event && event.key !== Qt.Key_Escape) {
            root.userInteracted();
        }
        if (!root.twoStageEnabled) return false;
        if (root.stage === "cover") {
            if (isModifier || event.key === Qt.Key_Escape) {
                return true;
            }
            root.handleStageEvent("keypress");
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Up) {
                return true;
            }
            return false;
        }
        if (event.key === Qt.Key_Escape && !root.powerMenuOpen) {
            root.returnToCover();
            return true;
        }
        root.resetAuthIdleTimer();
        return false;
    }

    function togglePowerMenu() {
        if (!locked) return;
        root.userInteracted();
        powerMenuOpen = !powerMenuOpen;
    }

    function closePowerMenu() {
        powerConfirmAction = "";
        powerConfirmTimer.stop();
        powerMenuOpen = false;
    }

    function _beginPendingPower(subcmd) {
        if (subcmd !== "reboot" && subcmd !== "poweroff") return;
        if (pendingPowerAction.length > 0) return;
        powerConfirmAction = "";
        powerConfirmTimer.stop();
        powerMenuOpen = false;
        pendingPowerAction = subcmd;
        pendingPowerClearTimer.restart();
    }

    function _requestConfirmedPower(subcmd) {
        if ((subcmd === "reboot" || subcmd === "poweroff") && pendingPowerAction.length > 0) {
            return;
        }
        if (powerConfirmAction === subcmd) {
            powerConfirmAction = "";
            powerConfirmTimer.stop();
            _runSystemctl(subcmd);
        } else {
            powerConfirmAction = subcmd;
            powerConfirmTimer.restart();
        }
    }

    function _runSystemctl(subcmd) {
        if ((subcmd === "reboot" || subcmd === "poweroff") && pendingPowerAction.length > 0) {
            powerConfirmAction = "";
            powerConfirmTimer.stop();
            powerMenuOpen = false;
            return;
        }
        powerConfirmAction = "";
        powerConfirmTimer.stop();
        powerMenuOpen = false;
        if (subcmd === "reboot" || subcmd === "poweroff") {
            _beginPendingPower(subcmd);
        }
        powerProc.running = false;
        powerProc.command = ["systemctl", subcmd];
        powerProc.running = true;
    }

    function lock() {
        if (locked) return;
        powerMenuOpen = false;
        pendingPowerAction = "";
        pendingPowerClearTimer.stop();
        stage = LockScreenModel.initialStage(Profile.isTablet, twoStageConfig);
        locked = true;
        pamAuth.beginSession();
        _syncIdleTimer();
        lockEngaged();
    }

    function unlock() {
        if (!locked) return;
        root.userInteracted();
        powerConfirmAction = "";
        powerConfirmTimer.stop();
        powerMenuOpen = false;
        pendingPowerAction = "";
        pendingPowerClearTimer.stop();
        authIdleTimer.stop();
        locked = false;
        stage = LockScreenModel.initialStage(Profile.isTablet, twoStageConfig);
        pamAuth.endSession();
        lockReleased();
    }

    Timer {
        id: powerConfirmTimer
        interval: 3000
        repeat: false
        onTriggered: root.powerConfirmAction = ""
    }

    Timer {
        id: pendingPowerClearTimer
        objectName: "lockPendingPowerClearTimer"
        interval: 15000
        repeat: false
        onTriggered: root.pendingPowerAction = ""
    }

    Timer {
        id: authIdleTimer
        objectName: "lockAuthIdleTimer"
        interval: LockScreenModel.AUTH_IDLE_RETURN_MS
        repeat: false
        onTriggered: {
            if (root.locked && root.twoStageEnabled && root.stage === "auth" && !root.powerMenuOpen) {
                root.handleStageEvent("auth-timeout");
            }
        }
    }

    Process {
        id: powerProc
        objectName: "lockPowerProc"
    }

    PamAuthService {
        id: pamAuth
        onUnlocked: root.unlock()
    }

    Connections {
        target: pamAuth
        function onInputTextChanged() {
            root.resetAuthIdleTimer();
        }
    }

    WlSessionLock {
        id: sessionLock
        objectName: "sessionLock"
        locked: root.locked

        surface: Component {
            WlSessionLockSurface {
                id: lockSurface
                color: Theme.flintWell

                AuthScreenScaffold {
                    id: lockRootItem
                    objectName: "lockRootItem"
                    anchors.fill: parent
                    authController: pamAuth
                    interactive: true
                    hideDefaultBackdrop: root.useBlurredDesktop || root.useWallpaperBackdrop
                    authContentVisible: !root.twoStageEnabled || root.stage === "auth"
                    beforeKeyHandler: function(event) { return root._handleBeforeKey(event); }
                    authSpacing: 24
                    onPowerTransitionStarted: function(action) { root._beginPendingPower(action); }

                    backdropContent: [
                        ScreencopyView {
                            id: desktopSnapshot
                            anchors.fill: parent
                            captureSource: root.useBlurredDesktop ? lockSurface.screen : null
                            live: false
                            visible: root.useBlurredDesktop
                        },

                        Rectangle {
                            anchors.fill: parent
                            visible: root.useBlurredDesktop
                            color: "#c70c0e10"
                        },

                        Image {
                            id: lockWallpaperImage
                            objectName: "lockWallpaperImage"
                            anchors.fill: parent
                            source: (root.useWallpaperBackdrop && !root.useBlurredDesktop) ? root.wallpaperSource : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            visible: root.useWallpaperBackdrop && !root.useBlurredDesktop && status === Image.Ready
                        },

                        Rectangle {
                            objectName: "lockWallpaperScrim"
                            anchors.fill: parent
                            visible: root.useWallpaperBackdrop && !root.useBlurredDesktop
                            color: "#c70c0e10"
                        }
                    ]

                    Grid {
                        id: lockMainGrid
                        objectName: "lockMainGrid"
                        columns: (lockRootItem.width >= 900 && (root.hasMediaCard || root.hasNotificationCard)) ? 2 : 1
                            columnSpacing: 28
                            rowSpacing: 16
                            verticalItemAlignment: Grid.AlignVCenter
                            horizontalItemAlignment: Grid.AlignHCenter

                            Surface {
                                objectName: "lockAuthCard"
                                width: Math.min(368, Math.max(280, lockRootItem.width - 32))
                                height: cardCol.implicitHeight + 52
                                radius: Theme.chamferLg
                                color: Theme.flintBase
                                elevation: "panel"
                                showTopHighlight: true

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
                                        showCornerNotch: true
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: pamAuth.username
                                        color: Theme.chalkText
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.px(16)
                                        font.weight: Font.DemiBold
                                        font.letterSpacing: 0.8
                                    }

                                    PinKeypad {
                                        objectName: "lockPinKeypad"
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        inputText: pamAuth.inputText
                                        pinDotCount: pamAuth.maxPinLength > 0 ? Math.min(12, pamAuth.maxPinLength) : 6
                                        showSubmitButton: !pamAuth.autoSubmitPin
                                        keypadVisible: pamAuth.mode === "pin"
                                        passwordVisible: pamAuth.responseVisible
                                        busy: pamAuth.busy
                                        errorState: pamAuth.errorMessage.length > 0
                                        placeholderText: pamAuth.promptMessage || "PIN / Password"
                                        onDigitPressed: function(d) { root.resetAuthIdleTimer(); pamAuth.appendChar(d); }
                                        onBackspacePressed: { root.resetAuthIdleTimer(); pamAuth.backspace(); }
                                        onSubmitPressed: { root.resetAuthIdleTimer(); pamAuth.submit(); }
                                        onInputEdited: function(t) { root.resetAuthIdleTimer(); pamAuth.setInput(t); }
                                        onModeToggled: { root.resetAuthIdleTimer(); pamAuth.toggleMode(); }
                                    }

                                    Text {
                                        visible: pamAuth.errorMessage.length > 0 || pamAuth.pamPreflightWarning.length > 0
                                        width: parent.width
                                        horizontalAlignment: Text.AlignHCenter
                                        wrapMode: Text.WordWrap
                                        text: pamAuth.errorMessage.length > 0 ? pamAuth.errorMessage : pamAuth.pamPreflightWarning
                                        color: Theme.dangerOxide
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.px(12)
                                        font.weight: Font.Medium
                                    }

                                    Text {
                                        visible: pamAuth.errorMessage.length === 0 && pamAuth.infoMessage.length > 0
                                        width: parent.width
                                        horizontalAlignment: Text.AlignHCenter
                                        wrapMode: Text.WordWrap
                                        text: pamAuth.infoMessage
                                        color: Theme.flintTextMuted
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.px(12)
                                    }
                                }
                            }

                            // Companion column for MPRIS Media Card & Privacy-Aware Notification Summary
                            Column {
                                objectName: "lockCompanionColumn"
                                visible: (root.hasMediaCard || root.hasNotificationCard)
                                    && !((!root.twoStageEnabled || root.stage === "auth")
                                        && (lockRootItem.width < 900 || lockRootItem.showTouchKeyboard))
                                width: Math.min(368, Math.max(280, lockRootItem.width - 32))
                                spacing: 12

                                // MPRIS Media Card
                                Surface {
                                    objectName: "lockMediaCard"
                                    visible: root.hasMediaCard
                                    width: parent.width
                                    implicitHeight: lockMediaCol.implicitHeight + 28
                                    height: lockMediaCol.implicitHeight + 28
                                    radius: Theme.chamferLg
                                    color: Theme.flintBase
                                    elevation: "panel"
                                    showTopHighlight: true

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

                                            ChamferSurface {
                                                width: 44
                                                height: 44
                                                chamferTL: true
                                                chamferTR: true
                                                chamferBL: true
                                                chamferBR: true
                                                chamferSize: Theme.chamferSm
                                                fillColor: Theme.flintWell
                                                borderColor: Theme.hairlineOuter
                                                borderWidth: Theme.borderWidth
                                                cornerNotch: true
                                                sparkColor: Theme.sparkAmber

                                                Image {
                                                    anchors.fill: parent
                                                    anchors.margins: 3
                                                    source: (root.mprisService && root.mprisService.trackArtUrl) ? String(root.mprisService.trackArtUrl) : ""
                                                    fillMode: Image.PreserveAspectCrop
                                                    asynchronous: true
                                                    visible: status === Image.Ready
                                                }

                                                Text {
                                                    anchors.centerIn: parent
                                                    visible: !(root.mprisService && root.mprisService.trackArtUrl && String(root.mprisService.trackArtUrl).length > 0)
                                                    text: "󰎈"
                                                    color: Theme.chalkText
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
                                                    color: Theme.chalkText
                                                    font.family: Theme.fontSans
                                                    font.pixelSize: Theme.px(14)
                                                    font.weight: Font.DemiBold
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    width: parent.width
                                                    visible: text.length > 0
                                                    text: root.mprisService
                                                        ? String(root.mprisService.trackArtist || root.mprisService.trackAlbum || "")
                                                        : ""
                                                    color: Theme.flintTextMuted
                                                    font.family: Theme.fontSans
                                                    font.pixelSize: Theme.px(12)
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
                                                accessibleLabel: Strings.t("mediaPrev", Config.locale)
                                                onClicked: { root.resetAuthIdleTimer(); if (root.mprisService) root.mprisService.previous(); }
                                            }

                                            IconButton {
                                                objectName: "lockMediaPlayPause"
                                                iconText: (root.mprisService && root.mprisService.isPlaying) ? "󰏤" : "󰐊"
                                                variant: "accent"
                                                buttonSize: Profile.isTablet ? 44 : 36
                                                accessibleLabel: Strings.t("mediaPlayPause", Config.locale)
                                                onClicked: { root.resetAuthIdleTimer(); if (root.mprisService) root.mprisService.togglePlaying(); }
                                            }

                                            IconButton {
                                                objectName: "lockMediaNext"
                                                iconText: "󰒭"
                                                variant: "tonal"
                                                buttonSize: Profile.isTablet ? 44 : 36
                                                accessibleLabel: Strings.t("mediaNext", Config.locale)
                                                onClicked: { root.resetAuthIdleTimer(); if (root.mprisService) root.mprisService.next(); }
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
                                    radius: Theme.chamferLg
                                    color: Theme.flintBase
                                    elevation: "panel"
                                    showTopHighlight: true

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
                                                    color: Theme.flintTextMuted
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 13
                                                }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: "NOTIFICATIONS"
                                                    color: Theme.flintTextMuted
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: Theme.px(11)
                                                    font.weight: Font.DemiBold
                                                    font.letterSpacing: 0.8
                                                }
                                            }

                                            InlayBadge {
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: String(root.notificationSummary.totalCount)
                                                active: true
                                                showCornerNotch: false
                                                fontPixelSize: Theme.px(10)
                                                horizontalPadding: 6
                                                verticalPadding: 2
                                            }
                                        }

                                        Repeater {
                                            model: root.notificationSummary.items

                                            delegate: RecessedWell {
                                                id: lockNotifRow
                                                required property var modelData
                                                width: lockNotifCol.width
                                                implicitHeight: lockNotifRowCol.implicitHeight + 14
                                                height: lockNotifRowCol.implicitHeight + 14
                                                chamferTL: true
                                                chamferTR: true
                                                chamferBL: true
                                                chamferBR: true
                                                chamferSize: Theme.chamferSm
                                                fillColor: Theme.flintWell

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
                                                                color: Theme.sparkAmber
                                                                font.family: Theme.fontMono
                                                                font.pixelSize: 12
                                                            }

                                                            Text {
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                width: parent.width - ((root.showAndroidBadge && lockNotifRow.modelData.isAndroid) ? 17 : 0)
                                                                text: String(lockNotifRow.modelData.appName || "Notification")
                                                                color: Theme.chalkText
                                                                font.family: Theme.fontSans
                                                                font.pixelSize: Theme.px(12)
                                                                font.weight: Font.DemiBold
                                                                elide: Text.ElideRight
                                                            }
                                                        }

                                                        Text {
                                                            id: notifTimeText
                                                            anchors.right: parent.right
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            text: String(lockNotifRow.modelData.timestampText || "")
                                                            color: Theme.flintTextMuted
                                                            font.family: Theme.fontMono
                                                            font.pixelSize: Theme.px(11)
                                                            font.features: ({ "tnum": 1 })
                                                        }
                                                    }

                                                    Text {
                                                        width: parent.width
                                                        text: String(lockNotifRow.modelData.summary || "Notification")
                                                        color: root.hideNotificationContent ? Theme.flintTextMuted : Theme.chalkText
                                                        font.family: Theme.fontSans
                                                        font.pixelSize: Theme.px(12)
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        visible: !root.hideNotificationContent && String(lockNotifRow.modelData.body || "").length > 0
                                                        width: parent.width
                                                        text: String(lockNotifRow.modelData.body || "")
                                                        color: Theme.flintTextMuted
                                                        font.family: Theme.fontSans
                                                        font.pixelSize: Theme.px(11)
                                                        elide: Text.ElideRight
                                                    }
                                                }
                                            }
                                        }

                                        Text {
                                            visible: root.notificationSummary.overflowCount > 0
                                            width: parent.width
                                            horizontalAlignment: Text.AlignRight
                                            text: "+" + root.notificationSummary.overflowCount + " MORE"
                                            color: Theme.flintTextMuted
                                            font.family: Theme.fontMono
                                            font.pixelSize: Theme.px(10)
                                            font.weight: Font.Medium
                                            font.letterSpacing: 0.8
                                            font.features: ({ "tnum": 1 })
                                        }
                                    }
                                }
                            }
                        }
                    }

                Item {
                    id: lockAuthDragLayer
                    anchors.fill: parent
                    z: 1
                    enabled: root.twoStageEnabled && root.stage === "auth" && !root.powerMenuOpen

                    DragHandler {
                        id: lockAuthDragHandler
                        objectName: "lockAuthDragHandler"
                        target: null
                        xAxis.enabled: false
                        yAxis.enabled: true
                        dragThreshold: 12
                        grabPermissions: PointerHandler.TakeOverForbidden
                        property real dragDeltaY: 0
                        onTranslationChanged: dragDeltaY = translation.y
                        onActiveChanged: {
                            if (!active) {
                                if (dragDeltaY >= LockScreenModel.UNLOCK_SWIPE_MIN_PX) {
                                    root.returnToCover();
                                }
                                dragDeltaY = 0;
                            }
                        }
                    }
                }

                Item {
                    id: lockCancelBtn
                    objectName: "lockCancelBtn"
                    visible: root.twoStageEnabled && root.stage === "auth" && !root.powerMenuOpen
                    z: 3
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 22 + Profile.navBarHeight
                    height: 48
                    width: Math.max(112, cancelLbl.implicitWidth + 36)

                    ChamferSurface {
                        anchors.centerIn: parent
                        width: parent.width
                        height: 38
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: cancelTap.pressed ? Theme.chalkSurface : Theme.flintPlate
                        borderColor: cancelTap.pressed ? Theme.chalkSurface : Theme.hairlineOuter
                        borderWidth: Theme.borderWidth
                        transform: Translate { y: cancelTap.pressed ? 1 : 0 }

                        Text {
                            id: cancelLbl
                            anchors.centerIn: parent
                            text: Strings.t("cancel", Config.locale)
                            color: cancelTap.pressed ? Theme.inkOnChalk : Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(12)
                            font.weight: Font.Medium
                            font.letterSpacing: 0.8
                        }
                    }

                    TapHandler {
                        id: cancelTap
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: root.returnToCover()
                    }
                }

                Item {
                    id: lockCoverStage
                    objectName: "lockCoverStage"
                    anchors.fill: parent
                    z: 2
                    visible: root.twoStageEnabled && (root.stage === "cover" || opacity > 0.01)
                    enabled: root.twoStageEnabled && root.stage === "cover" && !root.powerMenuOpen
                    opacity: (root.twoStageEnabled && root.stage === "cover") ? 1.0 : 0.0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.panelTransitionMs
                            easing.type: Easing.OutQuart
                        }
                    }

                    transform: Translate {
                        y: (root.twoStageEnabled && root.stage === "cover") ? 0 : -24

                        Behavior on y {
                            NumberAnimation {
                                duration: Theme.panelTransitionMs
                                easing.type: Easing.OutQuart
                            }
                        }
                    }

                    DragHandler {
                        id: lockCoverDragHandler
                        objectName: "lockCoverDragHandler"
                        target: null
                        xAxis.enabled: false
                        yAxis.enabled: true
                        dragThreshold: 12
                        property real dragDeltaY: 0
                        onTranslationChanged: dragDeltaY = translation.y
                        onActiveChanged: {
                            if (!active) {
                                if (dragDeltaY <= -LockScreenModel.UNLOCK_SWIPE_MIN_PX) {
                                    root.userInteracted();
                                    root.handleStageEvent("swipe-up");
                                }
                                dragDeltaY = 0;
                            }
                        }
                    }

                    TapHandler {
                        id: lockCoverTapHandler
                        objectName: "lockCoverTapHandler"
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: root.revealAuth()
                    }

                    ClockHero {
                        id: lockCoverClockHero
                        objectName: "lockCoverClockHero"
                        dpmsOff: root.dpmsOff
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top
                        anchors.topMargin: root.hasRingingAlert
                            ? Math.max(180, Math.round(parent.height * 0.24))
                            : Math.round(parent.height * 0.12)
                        dateAbove: true
                        timePixelSize: lockSurface.height >= 900 ? 112 : 96
                        timeColor: Theme.chalkText
                        dateColor: Theme.chalkText
                    }

                    // Idle Clock / Timer / Calendar HUD below lockscreen time.
                    Row {
                        id: lockCoverClockHud
                        objectName: "lockCoverClockHud"
                        visible: root.hasClockHud
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: lockCoverClockHero.bottom
                        anchors.topMargin: 12
                        spacing: 8

                        ChamferSurface {
                            visible: !!root.nextAlarm
                            height: 28
                            width: lockAlarmHudText.implicitWidth + 18
                            chamferTL: false
                            chamferTR: true
                            chamferBL: false
                            chamferBR: false
                            chamferSize: Theme.chamferSm
                            fillColor: Theme.flintBase
                            borderColor: (root.nextAlarm && (root.nextAlarm.within30m || root.nextAlarm.snoozed))
                                ? Theme.sparkAmber
                                : Theme.hairlineOuter
                            borderWidth: Theme.borderWidth

                            Text {
                                id: lockAlarmHudText
                                anchors.centerIn: parent
                                text: {
                                    if (!root.nextAlarm) return "";
                                    const tStr = String(root.nextAlarm.time || "");
                                    if (root.hideNotificationContent) {
                                        return "󰀠 " + tStr + " " + Strings.t("clockCal.alarms.maskedLabel", Config.locale);
                                    }
                                    return "󰀠 " + tStr + (root.nextAlarm.label ? (" " + String(root.nextAlarm.label)) : "");
                                }
                                color: (root.nextAlarm && (root.nextAlarm.within30m || root.nextAlarm.snoozed))
                                    ? Theme.sparkAmber
                                    : Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(11)
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                            }
                        }

                        ChamferSurface {
                            visible: !!(root.shortestTimer || root.focusActive)
                            height: 28
                            width: lockTimerHudText.implicitWidth + 18
                            chamferTL: false
                            chamferTR: true
                            chamferBL: false
                            chamferBR: false
                            chamferSize: Theme.chamferSm
                            fillColor: Theme.flintBase
                            borderColor: root.shortestTimer ? Theme.sparkAmber : ClockCal.mineralColor("safeChalk")
                            borderWidth: Theme.borderWidth

                            Text {
                                id: lockTimerHudText
                                anchors.centerIn: parent
                                text: {
                                    if (root.shortestTimer) {
                                        return Strings.t("clockCal.timers.shortBadge", Config.locale) + " " + ClockCal.formatMMSS(Number(root.shortestTimer.remainingSec || 0) * 1000);
                                    }
                                    if (root.focusActive && root.clockCalendarService) {
                                        return Strings.t("clockCal.focus.phaseWork", Config.locale) + " "
                                            + ClockCal.formatMMSS(Number(root.clockCalendarService.focusRemainingSec || 0) * 1000);
                                    }
                                    return "";
                                }
                                color: root.shortestTimer ? Theme.sparkAmber : ClockCal.mineralColor("safeChalk")
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(11)
                                font.weight: Font.Bold
                                font.features: ({ "tnum": 1 })
                            }
                        }

                        ChamferSurface {
                            visible: !!root.nextCalendarEvent
                            height: 28
                            width: Math.min(220, lockEventHudRow.implicitWidth + 18)
                            chamferTL: false
                            chamferTR: true
                            chamferBL: false
                            chamferBR: false
                            chamferSize: Theme.chamferSm
                            fillColor: Theme.flintBase
                            borderColor: Theme.hairlineOuter
                            borderWidth: Theme.borderWidth

                            Row {
                                id: lockEventHudRow
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: 8
                                spacing: 6

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 3
                                    height: 14
                                    radius: 0
                                    color: (root.nextCalendarEvent && root.nextCalendarEvent.color)
                                        ? String(root.nextCalendarEvent.color)
                                        : (root.nextCalendarEvent ? ClockCal.mineralColor(root.nextCalendarEvent.colorToken) : Theme.sparkAmber)
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(implicitWidth, 186)
                                    text: {
                                        if (!root.nextCalendarEvent) return "";
                                        const tm = String(root.nextCalendarEvent.startTime || "");
                                        if (root.hideNotificationContent) {
                                            return tm + (tm.length > 0 ? " " : "") + Strings.t("clockCal.cal.hasEventMasked", Config.locale);
                                        }
                                        return tm + (tm.length > 0 ? " " : "") + String(root.nextCalendarEvent.title || root.nextCalendarEvent.summary || "");
                                    }
                                    color: Theme.chalkText
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(11)
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }

                    Flickable {
                        id: lockCoverCardsFlick
                        objectName: "lockCoverCardsFlick"
                        visible: root.hasMediaCard || root.hasNotificationCard
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: lockCoverClockHud.visible ? lockCoverClockHud.bottom : lockCoverClockHero.bottom
                        anchors.topMargin: 16
                        anchors.bottom: lockCoverHintCol.top
                        anchors.bottomMargin: 16
                        width: Math.min(420, parent.width - 40)
                        clip: true
                        contentWidth: width
                        contentHeight: lockCoverCards.implicitHeight
                        boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds
                        boundsMovement: Flickable.FollowBoundsBehavior
                        flickDeceleration: Theme.flickDeceleration
                        maximumFlickVelocity: Theme.flickMaxVelocity
                        rebound: Transition {
                            NumberAnimation {
                                properties: "x,y"
                                duration: Theme.elasticReboundMs
                                easing.type: Easing.OutQuint
                            }
                        }

                        Column {
                            id: lockCoverCards
                            objectName: "lockCoverCards"
                            width: lockCoverCardsFlick.width
                            y: Math.max(0, lockCoverCardsFlick.height - implicitHeight)
                            spacing: 12

                        Surface {
                            objectName: "lockCoverNotifCard"
                            visible: root.hasNotificationCard
                            width: parent.width
                            implicitHeight: coverNotifCol.implicitHeight + 24
                            height: coverNotifCol.implicitHeight + 24
                            radius: Theme.chamferLg
                            color: Theme.flintBase
                            elevation: "panel"
                            showTopHighlight: true

                            Column {
                                id: coverNotifCol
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
                                            color: Theme.flintTextMuted
                                            font.family: Theme.fontMono
                                            font.pixelSize: 13
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "NOTIFICATIONS"
                                            color: Theme.flintTextMuted
                                            font.family: Theme.fontMono
                                            font.pixelSize: Theme.px(11)
                                            font.weight: Font.DemiBold
                                            font.letterSpacing: 0.8
                                        }
                                    }

                                    InlayBadge {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: String(root.notificationSummary.totalCount)
                                        active: true
                                        showCornerNotch: false
                                        fontPixelSize: Theme.px(10)
                                        horizontalPadding: 6
                                        verticalPadding: 2
                                    }
                                }

                                Repeater {
                                    model: root.notificationSummary.items

                                    delegate: RecessedWell {
                                        id: coverNotifRow
                                        required property var modelData
                                        width: coverNotifCol.width
                                        implicitHeight: coverNotifRowCol.implicitHeight + 14
                                        height: coverNotifRowCol.implicitHeight + 14
                                        chamferTL: true
                                        chamferTR: true
                                        chamferBL: true
                                        chamferBR: true
                                        chamferSize: Theme.chamferSm
                                        fillColor: Theme.flintWell

                                        Column {
                                            id: coverNotifRowCol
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
                                                    anchors.right: coverNotifTimeText.left
                                                    anchors.rightMargin: 8
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    spacing: 5

                                                    Text {
                                                        visible: root.showAndroidBadge && !!coverNotifRow.modelData.isAndroid
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: "󰀲"
                                                        color: Theme.sparkAmber
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: 12
                                                    }

                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: parent.width - ((root.showAndroidBadge && coverNotifRow.modelData.isAndroid) ? 17 : 0)
                                                        text: String(coverNotifRow.modelData.appName || "Notification")
                                                        color: Theme.chalkText
                                                        font.family: Theme.fontSans
                                                        font.pixelSize: Theme.px(12)
                                                        font.weight: Font.DemiBold
                                                        elide: Text.ElideRight
                                                    }
                                                }

                                                Text {
                                                    id: coverNotifTimeText
                                                    anchors.right: parent.right
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: String(coverNotifRow.modelData.timestampText || "")
                                                    color: Theme.flintTextMuted
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: Theme.px(11)
                                                    font.features: ({ "tnum": 1 })
                                                }
                                            }

                                            Text {
                                                width: parent.width
                                                text: String(coverNotifRow.modelData.summary || "Notification")
                                                color: root.hideNotificationContent ? Theme.flintTextMuted : Theme.chalkText
                                                font.family: Theme.fontSans
                                                font.pixelSize: Theme.px(12)
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }
                                }

                                Text {
                                    visible: root.notificationSummary.overflowCount > 0
                                    width: parent.width
                                    horizontalAlignment: Text.AlignRight
                                    text: "+" + root.notificationSummary.overflowCount + " MORE"
                                    color: Theme.flintTextMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(10)
                                    font.weight: Font.Medium
                                    font.letterSpacing: 0.8
                                    font.features: ({ "tnum": 1 })
                                }
                            }
                        }

                        Surface {
                            objectName: "lockCoverMediaCard"
                            visible: root.hasMediaCard
                            width: parent.width
                            implicitHeight: coverMediaCol.implicitHeight + 24
                            height: coverMediaCol.implicitHeight + 24
                            radius: Theme.chamferLg
                            color: Theme.flintBase
                            elevation: "panel"
                            showTopHighlight: true

                            MouseArea {
                                anchors.fill: parent
                            }

                            Column {
                                id: coverMediaCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 12
                                spacing: 10

                                Row {
                                    width: parent.width
                                    spacing: 12

                                    ChamferSurface {
                                        width: 44
                                        height: 44
                                        chamferTL: true
                                        chamferTR: true
                                        chamferBL: true
                                        chamferBR: true
                                        chamferSize: Theme.chamferSm
                                        fillColor: Theme.flintWell
                                        borderColor: Theme.hairlineOuter
                                        borderWidth: Theme.borderWidth
                                        cornerNotch: true
                                        sparkColor: Theme.sparkAmber

                                        Image {
                                            anchors.fill: parent
                                            anchors.margins: 3
                                            source: (root.mprisService && root.mprisService.trackArtUrl) ? String(root.mprisService.trackArtUrl) : ""
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            visible: status === Image.Ready
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            visible: !(root.mprisService && root.mprisService.trackArtUrl && String(root.mprisService.trackArtUrl).length > 0)
                                            text: "󰎈"
                                            color: Theme.chalkText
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
                                            color: Theme.chalkText
                                            font.family: Theme.fontSans
                                            font.pixelSize: Theme.px(14)
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            width: parent.width
                                            visible: text.length > 0
                                            text: root.mprisService
                                                ? String(root.mprisService.trackArtist || root.mprisService.trackAlbum || "")
                                                : ""
                                            color: Theme.flintTextMuted
                                            font.family: Theme.fontSans
                                            font.pixelSize: Theme.px(12)
                                            elide: Text.ElideRight
                                        }
                                    }
                                }

                                Row {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    spacing: 12

                                    IconButton {
                                        objectName: "lockCoverMediaPrev"
                                        iconText: "󰒮"
                                        variant: "tonal"
                                        buttonSize: 44
                                        accessibleLabel: Strings.t("mediaPrev", Config.locale)
                                        onClicked: { if (root.mprisService) root.mprisService.previous(); }
                                    }

                                    IconButton {
                                        objectName: "lockCoverMediaPlayPause"
                                        iconText: (root.mprisService && root.mprisService.isPlaying) ? "󰏤" : "󰐊"
                                        variant: "accent"
                                        buttonSize: 44
                                        accessibleLabel: Strings.t("mediaPlayPause", Config.locale)
                                        onClicked: { if (root.mprisService) root.mprisService.togglePlaying(); }
                                    }

                                    IconButton {
                                        objectName: "lockCoverMediaNext"
                                        iconText: "󰒭"
                                        variant: "tonal"
                                        buttonSize: 44
                                        accessibleLabel: Strings.t("mediaNext", Config.locale)
                                        onClicked: { if (root.mprisService) root.mprisService.next(); }
                                    }
                                }
                            }
                        }
                        }
                    }

                    Column {
                        id: lockCoverHintCol
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 18 + Profile.navBarHeight
                        spacing: 10

                        Text {
                            objectName: "lockSwipeHintLabel"
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Strings.t("lockSwipeToUnlock", Config.locale)
                            color: Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(12)
                            font.weight: Font.Medium
                            font.letterSpacing: 0.8
                        }

                        Rectangle {
                            objectName: "lockCoverHomePill"
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 136
                            height: 4
                            radius: 0
                            color: Theme.chalkSurface
                            opacity: 0.72
                        }
                    }
                }

                // Pre-auth Actionable Ringing Overlay (alarm / expired timer, zero blur, >= 56px touch targets).
                ChamferSurface {
                    id: lockPreAuthRingingBanner
                    objectName: "lockPreAuthRingingBanner"
                    readonly property bool isAlarm: !!root.ringingAlarm
                    readonly property string accentHex: isAlarm ? Theme.dangerOxide : Theme.sparkAmber
                    visible: root.hasRingingAlert
                    z: 8
                    anchors.top: parent.top
                    anchors.topMargin: 28
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(480, Math.max(300, parent.width - 32))
                    implicitHeight: ringingCol.implicitHeight + 32
                    height: implicitHeight
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferLg
                    fillColor: Theme.flintBase
                    borderColor: accentHex
                    borderWidth: 2
                    topSparkActive: true
                    sparkColor: accentHex

                    // Block taps from dismissing into auth / cover tap handler.
                    MouseArea {
                        anchors.fill: parent
                    }

                    Column {
                        id: ringingCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 16
                        spacing: 12

                        Row {
                            width: parent.width
                            spacing: 10

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: lockPreAuthRingingBanner.isAlarm ? "󰀠" : "󰔟"
                                color: lockPreAuthRingingBanner.accentHex
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(22)
                            }

                            Column {
                                width: Math.max(80, parent.width - 36)
                                spacing: 2

                                Text {
                                    width: parent.width
                                    text: lockPreAuthRingingBanner.isAlarm
                                        ? Strings.t("clockCal.alarms.ringingTitle", Config.locale)
                                        : Strings.t("clockCal.timers.ringing", Config.locale)
                                    color: lockPreAuthRingingBanner.accentHex
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(11)
                                    font.weight: Font.Bold
                                    font.letterSpacing: 0.8
                                }

                                Text {
                                    width: parent.width
                                    text: {
                                        if (lockPreAuthRingingBanner.isAlarm) {
                                            const tm = String(root.ringingAlarm.time || "");
                                            if (root.hideNotificationContent) {
                                                return tm + " · " + Strings.t("clockCal.alarms.maskedLabel", Config.locale);
                                            }
                                            return tm + (root.ringingAlarm.label ? (" · " + String(root.ringingAlarm.label)) : "");
                                        }
                                        if (root.hideNotificationContent) {
                                            return Strings.t("clockCal.timers.maskedLabel", Config.locale);
                                        }
                                        return String((root.expiredTimer && root.expiredTimer.label) || Strings.t("clockCal.timers.title", Config.locale));
                                    }
                                    color: Theme.chalkText
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(18)
                                    font.weight: Font.Bold
                                    font.features: ({ "tnum": 1 })
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        Row {
                            width: parent.width
                            spacing: 10

                            // Primary pre-auth action: Snooze (alarm) or +1:00 (timer).
                            ChamferSurface {
                                id: lockRingingPrimaryBtn
                                objectName: lockPreAuthRingingBanner.isAlarm ? "lockRingingSnoozeBtn" : "lockRingingAdd60sBtn"
                                width: Math.floor((parent.width - 10) / 2)
                                height: 56
                                chamferTL: false
                                chamferTR: true
                                chamferBL: false
                                chamferBR: false
                                chamferSize: Theme.chamferSm
                                fillColor: primaryRingTap.pressed ? Theme.surfacePress : Theme.flintPlate
                                borderColor: Theme.hairlineOuter
                                borderWidth: Theme.borderWidth

                                Text {
                                    anchors.centerIn: parent
                                    text: lockPreAuthRingingBanner.isAlarm
                                        ? Strings.t("clockCal.alarms.snooze", Config.locale, { min: (root.ringingAlarm && root.ringingAlarm.snoozeMin) ? root.ringingAlarm.snoozeMin : 9 })
                                        : Strings.t("clockCal.timers.add60s", Config.locale)
                                    color: Theme.chalkText
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(14)
                                    font.weight: Font.Bold
                                }

                                TapHandler {
                                    id: primaryRingTap
                                    gesturePolicy: TapHandler.ReleaseWithinBounds
                                    onTapped: {
                                        root.userInteracted();
                                        if (!root.clockCalendarService) return;
                                        if (lockPreAuthRingingBanner.isAlarm && root.ringingAlarm) {
                                            root.clockCalendarService.snoozeAlarm(root.ringingAlarm.id);
                                        } else if (root.expiredTimer) {
                                            root.clockCalendarService.addTimerMinute(root.expiredTimer.id);
                                        }
                                    }
                                }
                            }

                            // Dismiss pre-auth action.
                            ChamferSurface {
                                id: lockRingingDismissBtn
                                objectName: "lockRingingDismissBtn"
                                width: Math.floor((parent.width - 10) / 2)
                                height: 56
                                chamferTL: false
                                chamferTR: true
                                chamferBL: false
                                chamferBR: false
                                chamferSize: Theme.chamferSm
                                fillColor: dismissRingTap.pressed
                                    ? Theme.surfacePress
                                    : (lockPreAuthRingingBanner.isAlarm ? Theme.dangerFill : Theme.chalkSurface)
                                borderColor: lockPreAuthRingingBanner.isAlarm ? Theme.dangerOxide : Theme.chalkSurface
                                borderWidth: Theme.borderWidth

                                Text {
                                    anchors.centerIn: parent
                                    text: Strings.t("clockCal.alarms.dismiss", Config.locale)
                                    color: lockPreAuthRingingBanner.isAlarm ? Theme.dangerFg : Theme.inkOnChalk
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(14)
                                    font.weight: Font.Bold
                                }

                                TapHandler {
                                    id: dismissRingTap
                                    gesturePolicy: TapHandler.ReleaseWithinBounds
                                    onTapped: {
                                        root.userInteracted();
                                        if (!root.clockCalendarService) return;
                                        if (lockPreAuthRingingBanner.isAlarm && root.ringingAlarm) {
                                            root.clockCalendarService.dismissAlarm(root.ringingAlarm.id);
                                        } else if (root.expiredTimer) {
                                            root.clockCalendarService.dismissTimer(root.expiredTimer.id);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Item {
                    id: lockPowerMenuOverlay
                    objectName: "lockPowerMenuOverlay"
                    anchors.fill: parent
                    visible: root.locked && root.powerMenuOpen
                    z: 10
                    focus: visible

                    onVisibleChanged: {
                        if (visible) {
                            lockPowerSuspendBtn.forceActiveFocus();
                        } else {
                            lockRootItem.forceActiveFocus();
                        }
                    }

                    Component.onCompleted: {
                        if (visible) {
                            lockPowerSuspendBtn.forceActiveFocus();
                        }
                    }

                    Keys.onEscapePressed: function(event) {
                        root.closePowerMenu();
                        event.accepted = true;
                    }

                    PopupScrim {
                        id: lockPowerMenuScrim
                        objectName: "lockPowerMenuScrim"
                        anchors.fill: parent
                        active: lockPowerMenuOverlay.visible
                        onDismissed: root.closePowerMenu()
                    }

                    Surface {
                        id: lockPowerMenuCard
                        objectName: "lockPowerMenuCard"
                        anchors.centerIn: parent
                        implicitWidth: lockPowerActionsRow.implicitWidth + 36
                        implicitHeight: lockPowerActionsRow.implicitHeight + 32
                        radius: Theme.chamferLg
                        elevation: "high"
                        showTopHighlight: true

                        MouseArea {
                            anchors.fill: parent
                        }

                        Row {
                            id: lockPowerActionsRow
                            anchors.centerIn: parent
                            spacing: Profile.isTablet ? 18 : 14

                            IconButton {
                                id: lockPowerSuspendBtn
                                objectName: "lockPowerSuspendBtn"
                                iconText: "󰤄"
                                variant: "tonal"
                                buttonSize: Profile.isTablet ? 64 : 56
                                accessibleLabel: Strings.t("powerSuspend", Config.locale)
                                KeyNavigation.left: lockPowerPoweroffBtn
                                KeyNavigation.right: lockPowerRebootBtn
                                onClicked: root._runSystemctl("suspend")
                            }

                            IconButton {
                                id: lockPowerRebootBtn
                                objectName: "lockPowerRebootBtn"
                                iconText: "󰜉"
                                variant: root.powerConfirmAction === "reboot" ? "dangerConfirm" : "danger"
                                confirmLabel: Strings.t("powerReboot", Config.locale)
                                buttonSize: Profile.isTablet ? 64 : 56
                                accessibleLabel: root.powerConfirmAction === "reboot" ? Strings.t("powerRebootConfirm", Config.locale) : Strings.t("powerReboot", Config.locale)
                                KeyNavigation.left: lockPowerSuspendBtn
                                KeyNavigation.right: lockPowerPoweroffBtn
                                onClicked: root._requestConfirmedPower("reboot")
                            }

                            IconButton {
                                id: lockPowerPoweroffBtn
                                objectName: "lockPowerPoweroffBtn"
                                iconText: "󰐥"
                                variant: root.powerConfirmAction === "poweroff" ? "dangerConfirm" : "danger"
                                confirmLabel: Strings.t("powerPoweroff", Config.locale)
                                buttonSize: Profile.isTablet ? 64 : 56
                                accessibleLabel: root.powerConfirmAction === "poweroff" ? Strings.t("powerPoweroffConfirm", Config.locale) : Strings.t("powerPoweroff", Config.locale)
                                KeyNavigation.left: lockPowerRebootBtn
                                KeyNavigation.right: lockPowerSuspendBtn
                                onClicked: root._requestConfirmedPower("poweroff")
                            }
                        }
                    }
                }

                Item {
                    id: lockPendingPowerOverlay
                    objectName: "lockPendingPowerOverlay"
                    anchors.fill: parent
                    visible: root.locked && root.pendingPowerAction.length > 0
                    z: 12
                    enabled: false

                    ChamferSurface {
                        id: lockPendingPowerPlate
                        objectName: "lockPendingPowerPlate"
                        anchors.centerIn: parent
                        width: Math.min(360, Math.max(220, lockPendingPowerLabel.implicitWidth + 56))
                        height: Math.max(64, lockPendingPowerLabel.implicitHeight + 36)
                        chamferTL: true
                        chamferTR: true
                        chamferBL: true
                        chamferBR: true
                        chamferSize: Theme.chamferMd
                        fillColor: Theme.flintBase
                        borderColor: Theme.sparkAmber
                        borderWidth: Theme.borderWidth
                        insetHairline: true
                        insetColor: Theme.hairlineInner
                        cornerNotch: true
                        sparkColor: Theme.sparkAmber

                        Text {
                            id: lockPendingPowerLabel
                            objectName: "lockPendingPowerLabel"
                            anchors.centerIn: parent
                            text: root.pendingPowerAction === "poweroff"
                                ? Strings.t("powerShuttingDown", Config.locale)
                                : (root.pendingPowerAction === "reboot"
                                    ? Strings.t("powerRebooting", Config.locale)
                                    : "")
                            color: Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(15)
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.8
                        }
                    }
                }
                }
            }
        }
    }
