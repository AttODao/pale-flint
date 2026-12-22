pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/NetworkListModel.js" as NetworkListModel

// Touch-friendly inline Wi-Fi drawer shared by QuickSettingsShade and ControlCenter.
// Uses Qt6 TapHandler (ReleaseWithinBounds) with >=48px touch targets on tablet.
Surface {
    id: root

    property var networkService: null
    property var oskAutoService: null
    property string passwordPromptSsid: ""
    property bool showPassword: false
    property bool showHeader: true
    property bool fillHeight: false
    property int listMaxHeight: Profile.isTablet ? 260 : 220
    property string _confirmForgetSsid: ""

    signal scanRequested()
    signal connectRequested(string ssid, string password)
    signal disconnectRequested(string ssid)
    signal forgetRequested(string ssid)
    signal inputFocusChanged(bool focused)

    Timer {
        id: confirmForgetTimer
        interval: 3000
        repeat: false
        onTriggered: root._confirmForgetSsid = ""
    }

    function _requestForget(ssid) {
        const key = String(ssid || "");
        if (!key) return;
        if (root._confirmForgetSsid === key) {
            root._confirmForgetSsid = "";
            confirmForgetTimer.stop();
            if (root.passwordPromptSsid === key) {
                root.passwordPromptSsid = "";
                pwInput.text = "";
                root.showPassword = false;
            }
            if (root.networkService) {
                root.networkService.forgetNetwork(key);
            }
            root.forgetRequested(key);
        } else {
            root._confirmForgetSsid = key;
            confirmForgetTimer.restart();
        }
    }

    function _syncInputFocus() {
        const focused = !!(pwInput.activeFocus && root.visible && root.passwordPromptSsid.length > 0);
        root.inputFocusChanged(focused);
        if (root.oskAutoService) {
            root.oskAutoService.setShellInputFocused(focused, "wifi-drawer", focused ? pwInput : null);
        }
    }

    onVisibleChanged: {
        if (!visible) {
            root._confirmForgetSsid = "";
            confirmForgetTimer.stop();
            root._syncInputFocus();
        }
    }

    onPasswordPromptSsidChanged: {
        if (passwordPromptSsid.length === 0) {
            root._syncInputFocus();
        }
    }

    Connections {
        target: root.networkService
        ignoreUnknownSignals: true
        function onAuthRequired(ssid) {
            const targetSsid = String(ssid || "");
            if (!targetSsid) return;
            root.passwordPromptSsid = targetSsid;
            root.showPassword = false;
            pwInput.text = "";
            pwInput.forceActiveFocus();
            root._syncInputFocus();
        }
    }

    readonly property var entries: (networkService && ListUtil.isListLike(networkService.wifiEntries))
        ? ListUtil.toArray(networkService.wifiEntries)
        : []
    readonly property int rowHeight: Profile.isTablet ? 48 : 38
    readonly property string errorText: (networkService && networkService.lastError)
        ? String(networkService.lastError)
        : ""
    readonly property string connectingSsid: (networkService && networkService.connectingSsid)
        ? String(networkService.connectingSsid)
        : ""
    readonly property bool scanning: !!(networkService && networkService.scanning)

    elevation: "tonal"
    radius: Theme.chamferMd
    clip: true
    implicitHeight: topFixedCol.implicitHeight
        + (topFixedCol.implicitHeight > 0 ? 8 : 0)
        + Math.min(root.listMaxHeight, netListCol.implicitHeight)
        + (root.entries.length === 0 ? (emptyText.implicitHeight + 8) : 0)
        + 20

    function clearPasswordPrompt() {
        pwInput.text = "";
        root.passwordPromptSsid = "";
        root.showPassword = false;
    }

    function _submitPassword() {
        const ssid = root.passwordPromptSsid;
        const pw = pwInput.text;
        if (!ssid || pw.length === 0) return;
        pwInput.text = "";
        root.passwordPromptSsid = "";
        root.showPassword = false;
        if (root.networkService) {
            root.networkService.connectWithPassword(ssid, pw);
        }
        root.connectRequested(ssid, pw);
    }

    function _handleRowTap(entry) {
        if (!entry) return;
        const ssid = String(entry.ssid || entry.name || "");
        if (!ssid) return;
        if (entry.active || entry.connected) {
            return;
        }
        if (entry.secured && !entry.saved) {
            if (root.passwordPromptSsid === ssid) {
                root.passwordPromptSsid = "";
                pwInput.text = "";
            } else {
                root.passwordPromptSsid = ssid;
                root.showPassword = false;
                pwInput.text = "";
                pwInput.forceActiveFocus();
                root._syncInputFocus();
            }
            return;
        }
        root.passwordPromptSsid = "";
        pwInput.text = "";
        if (root.networkService) {
            root.networkService.connectWithPassword(ssid, "");
        }
        root.connectRequested(ssid, "");
    }

    Item {
        id: drawerCol
        anchors.fill: parent
        anchors.margins: 10

        // Sticky top region inside Wi-Fi view (header, errors, and OSK-safe top WPA password prompt).
        Column {
            id: topFixedCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 8

            // Header + Scan button
            Item {
                visible: root.showHeader
                width: parent.width
                height: Profile.isTablet ? 48 : 36

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    text: "WI-FI"
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(11)
                    font.weight: Font.Bold
                    font.letterSpacing: 0.8
                }

                ChamferSurface {
                    id: scanBtn
                    objectName: "wifiScanBtn"
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: Profile.isTablet ? 48 : 30
                    width: Math.min(Math.max(48, parent.width - 60), Math.max(Profile.isTablet ? 88 : 64, scanLabel.implicitWidth + 24))
                    clip: true
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferSm
                    fillColor: scanTap.pressed
                        ? Theme.surfacePress
                        : ((!Profile.isTablet && scanHover.hovered) ? Theme.surfaceHigh : Theme.flintWell)
                    borderColor: Theme.hairlineOuter
                    borderWidth: Theme.borderWidth

                    Text {
                        id: scanLabel
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, Math.max(0, parent.width - 12))
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: root.scanning ? "スキャン中..." : "スキャン"
                        color: Theme.chalkText
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(12)
                        font.weight: Font.Medium
                    }

                    HoverHandler {
                        id: scanHover
                        enabled: !Profile.isTablet
                    }

                    TapHandler {
                        id: scanTap
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: {
                            if (root.networkService) {
                                root.networkService.scan();
                            }
                            root.scanRequested();
                        }
                    }
                }
            }

            // Status / Error banner
            Text {
                visible: root.errorText.length > 0
                width: parent.width
                text: root.errorText
                color: Theme.danger
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(12)
                wrapMode: Text.WordWrap
            }

            Text {
                visible: root.connectingSsid.length > 0 && root.errorText.length === 0
                width: parent.width
                text: root.connectingSsid + " に接続中..."
                color: Theme.inkMuted
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(12)
                elide: Text.ElideRight
            }

            // Inline WPA password prompt (pinned at top above futaba OSK zone)
            ChamferSurface {
                id: pwBox
                objectName: "wifiPasswordBox"
                visible: root.passwordPromptSsid.length > 0
                width: parent.width
                implicitHeight: pwCol.implicitHeight + 16
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: false
                chamferSize: Theme.chamferSm
                fillColor: Theme.flintBase
                borderColor: Theme.hairlineOuter
                borderWidth: Theme.borderWidth

                Column {
                    id: pwCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 8
                    spacing: 8

                    Text {
                        width: parent.width
                        text: root.passwordPromptSsid + " のパスワード"
                        color: Theme.chalkText
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(12)
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }

                    Row {
                        width: parent.width
                        spacing: 6

                        RecessedWell {
                            width: Math.max(0, parent.width - showPwBtn.width - 6)
                            height: Profile.isTablet ? 48 : 38
                            fillColor: Theme.flintWell
                            topBorderColor: pwInput.activeFocus ? Theme.sparkAmber : Theme.wellBorder
                            bottomBorderColor: pwInput.activeFocus ? Theme.sparkAmber : Theme.wellCatchlight

                            TextInput {
                                id: pwInput
                                objectName: "wifiPasswordInput"
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.chalkText
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(13)
                                echoMode: root.showPassword ? TextInput.Normal : TextInput.Password
                                Accessible.role: Accessible.EditableText
                                Accessible.name: "Wi-Fi パスワード"
                                onActiveFocusChanged: root._syncInputFocus()
                                onAccepted: root._submitPassword()
                                Keys.onEscapePressed: function(event) {
                                    root.clearPasswordPrompt();
                                    event.accepted = true;
                                }
                            }

                            Text {
                                visible: pwInput.text.length === 0
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: "WPA パスワード"
                                color: Theme.flintTextMuted
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(12)
                            }
                        }

                        ChamferSurface {
                            id: showPwBtn
                            objectName: "wifiShowPwBtn"
                            width: Profile.isTablet ? 48 : 38
                            height: Profile.isTablet ? 48 : 38
                            activeFocusOnTab: pwBox.visible
                            chamferTL: false
                            chamferTR: true
                            chamferBL: false
                            chamferBR: false
                            chamferSize: Theme.chamferSm
                            fillColor: showPwTap.pressed ? Theme.surfacePress : Theme.flintPlate
                            borderColor: showPwBtn.activeFocus ? Theme.focusRing : Theme.controlBorder
                            borderWidth: showPwBtn.activeFocus ? 2 : Theme.borderWidth
                            Accessible.role: Accessible.Button
                            Accessible.name: root.showPassword ? "パスワードを隠す" : "パスワードを表示"

                            Keys.onReturnPressed: function(event) { root.showPassword = !root.showPassword; event.accepted = true; }
                            Keys.onEnterPressed: function(event) { root.showPassword = !root.showPassword; event.accepted = true; }
                            Keys.onSpacePressed: function(event) { root.showPassword = !root.showPassword; event.accepted = true; }

                            Text {
                                anchors.centerIn: parent
                                text: root.showPassword ? "󰈉" : "󰈈"
                                color: Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: 16
                            }

                            TapHandler {
                                id: showPwTap
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: root.showPassword = !root.showPassword
                            }
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        spacing: 8

                        ChamferSurface {
                            id: cancelPwBtn
                            objectName: "wifiCancelPwBtn"
                            height: Profile.isTablet ? 48 : 34
                            width: Math.min(88, Math.max(40, Math.floor((pwCol.width - 8) / 2)))
                            clip: true
                            chamferTL: false
                            chamferTR: true
                            chamferBL: false
                            chamferBR: false
                            chamferSize: Theme.chamferSm
                            fillColor: cancelPwTap.pressed
                                ? Theme.surfacePress
                                : ((!Profile.isTablet && cancelPwHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate)
                            borderColor: cancelPwBtn.activeFocus ? Theme.sparkAmber : Theme.hairlineOuter
                            borderWidth: cancelPwBtn.activeFocus ? 2 : Theme.borderWidth
                            activeFocusOnTab: pwBox.visible
                            Accessible.role: Accessible.Button
                            Accessible.name: "キャンセル"

                            Keys.onReturnPressed: function(event) {
                                root.clearPasswordPrompt();
                                event.accepted = true;
                            }
                            Keys.onEnterPressed: function(event) {
                                root.clearPasswordPrompt();
                                event.accepted = true;
                            }
                            Keys.onSpacePressed: function(event) {
                                root.clearPasswordPrompt();
                                event.accepted = true;
                            }

                            Text {
                                anchors.centerIn: parent
                                width: Math.min(implicitWidth, Math.max(0, parent.width - 8))
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: "キャンセル"
                                color: Theme.chalkText
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(12)
                            }

                            HoverHandler {
                                id: cancelPwHover
                                enabled: !Profile.isTablet
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                id: cancelPwTap
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: root.clearPasswordPrompt()
                            }
                        }

                        ChamferSurface {
                            id: connectBtn
                            objectName: "wifiConnectBtn"
                            readonly property bool canSubmit: pwInput.text.length > 0
                            height: Profile.isTablet ? 48 : 34
                            width: Math.min(88, Math.max(40, Math.floor((pwCol.width - 8) / 2)))
                            clip: true
                            opacity: canSubmit ? 1.0 : 0.45
                            chamferTL: false
                            chamferTR: true
                            chamferBL: false
                            chamferBR: false
                            chamferSize: Theme.chamferSm
                            fillColor: connectTap.pressed ? Theme.chalkText : Theme.chalkSurface
                            borderColor: connectBtn.activeFocus ? Theme.sparkAmber : Theme.chalkSurface
                            borderWidth: connectBtn.activeFocus ? 2 : Theme.borderWidth
                            cornerNotch: canSubmit
                            sparkColor: Theme.sparkAmber
                            activeFocusOnTab: pwBox.visible && canSubmit
                            Accessible.role: Accessible.Button
                            Accessible.name: "接続"

                            Keys.onReturnPressed: function(event) {
                                if (connectBtn.canSubmit) {
                                    root._submitPassword();
                                    event.accepted = true;
                                }
                            }
                            Keys.onEnterPressed: function(event) {
                                if (connectBtn.canSubmit) {
                                    root._submitPassword();
                                    event.accepted = true;
                                }
                            }
                            Keys.onSpacePressed: function(event) {
                                if (connectBtn.canSubmit) {
                                    root._submitPassword();
                                    event.accepted = true;
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                width: Math.min(implicitWidth, Math.max(0, parent.width - 8))
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: "接続"
                                color: Theme.inkOnChalk
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(12)
                                font.weight: Font.DemiBold
                            }

                            HoverHandler {
                                enabled: !Profile.isTablet
                                cursorShape: connectBtn.canSubmit ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                            }

                            TapHandler {
                                id: connectTap
                                enabled: connectBtn.canSubmit
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: root._submitPassword()
                            }
                        }
                    }
                }
            }
        }

        // Scrollable network list (single Flickable in sub-view mode)
        Flickable {
            id: netFlick
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: topFixedCol.bottom
            anchors.topMargin: topFixedCol.height > 0 ? 8 : 0
            height: root.entries.length === 0
                ? 0
                : (root.fillHeight
                    ? Math.max(48, parent.height - (topFixedCol.height + (topFixedCol.height > 0 ? 8 : 0)))
                    : Math.min(root.listMaxHeight, netListCol.implicitHeight))
            contentHeight: netListCol.implicitHeight
            clip: true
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
                id: netListCol
                width: parent.width
                spacing: 6

                Repeater {
                    model: root.entries

                    delegate: ChamferSurface {
                        id: netCard
                        required property var modelData
                        required property int index

                        readonly property string ssid: String(modelData.ssid || modelData.name || "")
                        readonly property bool isActive: !!(modelData.active || modelData.connected)
                        readonly property bool isSaved: !!modelData.saved
                        readonly property bool isSecured: !!modelData.secured
                        readonly property int sigPct: Number(modelData.signal || 0)

                        width: netListCol.width
                        implicitHeight: netCardCol.implicitHeight
                        height: implicitHeight
                        clip: true
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: netCard.isActive
                            ? Theme.chalkSurface
                            : (rowTap.pressed
                                ? Theme.surfacePress
                                : ((!Profile.isTablet && rowHover.hovered) ? Theme.surfaceHigh : Theme.flintWell))
                        borderColor: netCard.isActive ? Theme.chalkSurface : Theme.hairlineOuter
                        borderWidth: Theme.borderWidth
                        cornerNotch: netCard.isActive
                        sparkColor: Theme.sparkAmber

                        Column {
                            id: netCardCol
                            width: parent.width
                            spacing: 0

                            Item {
                                width: parent.width
                                height: root.rowHeight

                                Item {
                                    id: netRowHit
                                    objectName: "wifiRow_" + netCard.index
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    anchors.right: (netCard.isSaved && !netCard.isActive) ? forgetSavedBtn.left : parent.right

                                    Row {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 10
                                        anchors.right: badgesRow.left
                                        anchors.rightMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        clip: true
                                        spacing: 8

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: NetworkListModel.signalIcon(netCard.sigPct)
                                            color: netCard.isActive ? Theme.inkOnChalk : Theme.flintTextMuted
                                            font.family: Theme.fontMono
                                            font.pixelSize: 16
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: Math.max(0, parent.width - 26)
                                            text: netCard.ssid
                                            color: netCard.isActive ? Theme.inkOnChalk : Theme.chalkText
                                            font.family: Theme.fontSans
                                            font.pixelSize: Theme.px(13)
                                            font.weight: netCard.isActive ? Font.DemiBold : Font.Normal
                                            elide: Text.ElideRight
                                        }
                                    }

                                    Row {
                                        id: badgesRow
                                        anchors.right: parent.right
                                        anchors.rightMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 6

                                        Text {
                                            visible: netCard.isSecured
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "󰌾"
                                            color: netCard.isActive ? Theme.inkOnChalk : Theme.flintTextMuted
                                            font.family: Theme.fontMono
                                            font.pixelSize: 13
                                        }

                                        InlayBadge {
                                            visible: netCard.isActive || netCard.isSaved
                                            anchors.verticalCenter: parent.verticalCenter
                                            maxWidth: Math.max(50, Math.floor(netRowHit.width * 0.45))
                                            text: netCard.isActive ? "接続済み" : "保存済み"
                                            uppercase: false
                                            active: netCard.isActive
                                            showCornerNotch: false
                                            chamferSize: Theme.chamferSm
                                            fontPixelSize: Theme.px(10)
                                            horizontalPadding: 6
                                            verticalPadding: 2
                                            activeFillColor: Theme.flintBase
                                            activeTextColor: Theme.chalkSurface
                                            inactiveFillColor: Theme.flintPlate
                                            inactiveTextColor: Theme.flintTextMuted
                                            borderColor: netCard.isActive ? Theme.flintBase : Theme.hairlineOuter
                                        }
                                    }

                                    HoverHandler {
                                        id: rowHover
                                        enabled: !Profile.isTablet
                                    }

                                    TapHandler {
                                        id: rowTap
                                        gesturePolicy: TapHandler.ReleaseWithinBounds
                                        onTapped: root._handleRowTap(netCard.modelData)
                                    }
                                }

                                Rectangle {
                                    id: forgetSavedBtn
                                    readonly property bool confirming: root._confirmForgetSsid === netCard.ssid
                                    objectName: "wifiForgetSavedBtn_" + netCard.index
                                    visible: netCard.isSaved && !netCard.isActive
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: confirming ? (forgetSavedConfirmLbl.implicitWidth + 20) : (Profile.isTablet ? 48 : 38)
                                    height: parent.height
                                    radius: 0
                                    activeFocusOnTab: visible
                                    Accessible.role: Accessible.Button
                                    Accessible.name: confirming ? (netCard.ssid + " の削除を確定") : (netCard.ssid + " を削除")
                                    color: confirming
                                        ? Theme.dangerFill
                                        : (forgetSavedTap.pressed
                                            ? Qt.rgba(Theme.dangerOxide.r, Theme.dangerOxide.g, Theme.dangerOxide.b, 0.24)
                                            : "transparent")
                                    border.width: forgetSavedBtn.activeFocus ? 2 : 0
                                    border.color: Theme.focusRing

                                    Keys.onReturnPressed: function(event) { root._requestForget(netCard.ssid); event.accepted = true; }
                                    Keys.onEnterPressed: function(event) { root._requestForget(netCard.ssid); event.accepted = true; }
                                    Keys.onSpacePressed: function(event) { root._requestForget(netCard.ssid); event.accepted = true; }

                                    Text {
                                        visible: !forgetSavedBtn.confirming
                                        anchors.centerIn: parent
                                        text: "󰆴"
                                        color: Theme.dangerOxide
                                        font.family: Theme.fontMono
                                        font.pixelSize: 15
                                    }

                                    Text {
                                        id: forgetSavedConfirmLbl
                                        visible: forgetSavedBtn.confirming
                                        anchors.centerIn: parent
                                        text: "削除を確定"
                                        color: Theme.dangerFg
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(11)
                                        font.weight: Font.Bold
                                    }

                                    TapHandler {
                                        id: forgetSavedTap
                                        gesturePolicy: TapHandler.ReleaseWithinBounds
                                        onTapped: root._requestForget(netCard.ssid)
                                    }
                                }
                            }

                            // Active network actions: Disconnect & Forget
                            Row {
                                visible: netCard.isActive
                                width: parent.width
                                leftPadding: 10
                                rightPadding: 10
                                bottomPadding: 8
                                spacing: 8

                                ChamferSurface {
                                    id: disconnectBtn
                                    objectName: "wifiDisconnectBtn_" + netCard.index
                                    height: Profile.isTablet ? 48 : 32
                                    width: Math.max(40, Math.floor((netCardCol.width - 28) / 2))
                                    clip: true
                                    activeFocusOnTab: visible
                                    Accessible.role: Accessible.Button
                                    Accessible.name: netCard.ssid + " を切断"
                                    chamferTL: false
                                    chamferTR: true
                                    chamferBL: false
                                    chamferBR: false
                                    chamferSize: Theme.chamferSm
                                    fillColor: discTap.pressed ? Theme.surfacePress : Theme.flintBase
                                    borderColor: disconnectBtn.activeFocus ? Theme.focusRing : Theme.controlBorder
                                    borderWidth: disconnectBtn.activeFocus ? 2 : Theme.borderWidth

                                    Keys.onReturnPressed: function(event) {
                                        if (root.networkService) root.networkService.disconnectWifi(netCard.ssid);
                                        root.disconnectRequested(netCard.ssid);
                                        event.accepted = true;
                                    }
                                    Keys.onEnterPressed: function(event) {
                                        if (root.networkService) root.networkService.disconnectWifi(netCard.ssid);
                                        root.disconnectRequested(netCard.ssid);
                                        event.accepted = true;
                                    }
                                    Keys.onSpacePressed: function(event) {
                                        if (root.networkService) root.networkService.disconnectWifi(netCard.ssid);
                                        root.disconnectRequested(netCard.ssid);
                                        event.accepted = true;
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: "切断"
                                        color: Theme.chalkText
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(12)
                                        font.weight: Font.Medium
                                    }

                                    TapHandler {
                                        id: discTap
                                        gesturePolicy: TapHandler.ReleaseWithinBounds
                                        onTapped: {
                                            if (root.networkService) {
                                                root.networkService.disconnectWifi(netCard.ssid);
                                            }
                                            root.disconnectRequested(netCard.ssid);
                                        }
                                    }
                                }

                                ChamferSurface {
                                    id: forgetActiveBtn
                                    readonly property bool confirming: root._confirmForgetSsid === netCard.ssid
                                    objectName: "wifiForgetBtn_" + netCard.index
                                    height: Profile.isTablet ? 48 : 32
                                    width: Math.max(40, Math.floor((netCardCol.width - 28) / 2))
                                    clip: true
                                    activeFocusOnTab: visible
                                    Accessible.role: Accessible.Button
                                    Accessible.name: confirming ? (netCard.ssid + " の削除を確定") : (netCard.ssid + " を削除")
                                    chamferTL: false
                                    chamferTR: true
                                    chamferBL: false
                                    chamferBR: false
                                    chamferSize: Theme.chamferSm
                                    fillColor: confirming
                                        ? Theme.dangerFill
                                        : (forgetActiveTap.pressed ? Theme.dangerBg : Theme.flintBase)
                                    borderColor: forgetActiveBtn.activeFocus
                                        ? Theme.focusRing
                                        : Theme.dangerOxide
                                    borderWidth: forgetActiveBtn.activeFocus ? 2 : Theme.borderWidth

                                    Keys.onReturnPressed: function(event) { root._requestForget(netCard.ssid); event.accepted = true; }
                                    Keys.onEnterPressed: function(event) { root._requestForget(netCard.ssid); event.accepted = true; }
                                    Keys.onSpacePressed: function(event) { root._requestForget(netCard.ssid); event.accepted = true; }

                                    Text {
                                        anchors.centerIn: parent
                                        text: forgetActiveBtn.confirming ? "削除を確定" : "削除"
                                        color: forgetActiveBtn.confirming ? Theme.dangerFg : Theme.dangerOxide
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(12)
                                        font.weight: forgetActiveBtn.confirming ? Font.Bold : Font.Medium
                                    }

                                    TapHandler {
                                        id: forgetActiveTap
                                        gesturePolicy: TapHandler.ReleaseWithinBounds
                                        onTapped: root._requestForget(netCard.ssid)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        Text {
            id: emptyText
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: netFlick.bottom
            anchors.topMargin: 8
            visible: root.entries.length === 0
            text: root.scanning ? "ネットワークを検索中..." : "Wi-Fi ネットワークが見つかりません"
            color: Theme.inkMuted
            font.family: Theme.fontSans
            font.pixelSize: Theme.px(12)
            wrapMode: Text.Wrap
        }
    }
}
