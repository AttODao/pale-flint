pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/LockScreenModel.js" as LockScreenModel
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
    property bool locked: false
    property bool dpmsOff: false
    property bool powerMenuOpen: false
    property string powerConfirmAction: ""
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

    function _requestConfirmedPower(subcmd) {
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
        powerConfirmAction = "";
        powerConfirmTimer.stop();
        powerMenuOpen = false;
        powerProc.running = false;
        powerProc.command = ["systemctl", subcmd];
        powerProc.running = true;
    }

    function lock() {
        if (locked) return;
        powerMenuOpen = false;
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
                        anchors.topMargin: Math.round(parent.height * 0.12)
                        dateAbove: true
                        timePixelSize: lockSurface.height >= 900 ? 112 : 96
                        timeColor: Theme.chalkText
                        dateColor: Theme.chalkText
                    }

                    Flickable {
                        id: lockCoverCardsFlick
                        objectName: "lockCoverCardsFlick"
                        visible: root.hasMediaCard || root.hasNotificationCard
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: lockCoverClockHero.bottom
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
                }
            }
        }
    }
