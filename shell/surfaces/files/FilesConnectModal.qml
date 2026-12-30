pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/Strings.js" as Strings
import "../../core/FilesAppModel.js" as FilesAppModel
import "../../components"

// Mineral v2 4-protocol Connect Modal (OpenCloud / SFTP / SMB / WebDAV).
Item {
    id: root

    property var service: null
    property string protocol: "opencloud" // "opencloud" | "sftp" | "smb" | "webdav"
    property var ui: FilesAppModel.uiMetrics(false)

    signal closeRequested()

    property string serverUrl: (Config.files && Config.files.opencloud && Config.files.opencloud.serverUrl)
        ? String(Config.files.opencloud.serverUrl)
        : "https://cloud.attodao.cc"
    property string syncMode: (Config.files && Config.files.opencloud && Config.files.opencloud.syncMode)
        ? String(Config.files.opencloud.syncMode)
        : "virtual"
    property string host: ""
    property string port: ""
    property string username: ""
    property string shareName: ""
    property string remotePath: "/"
    property string password: ""
    property bool saveToKeyring: true
    property string errorMsg: ""

    readonly property var _sshHosts: root.service ? ListUtil.toArray(root.service.sshHosts) : []
    readonly property int _cardW: Math.min(500, Math.max(260, root.width - 16))
    readonly property int _cardH: Math.min(560, Math.max(220, root.height - 16))
    readonly property color _steelBlue: "#8FB1D4"
    readonly property color _safeChalk: "#9EC4A6"

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.55)
        ForgivingTapHandler { onActivated: root.closeRequested() }
    }

    ChamferSurface {
        id: modalBox
        objectName: "filesConnectModalCard"
        width: root._cardW
        height: root._cardH
        anchors.centerIn: parent
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintBase
        borderColor: Theme.hairlineOuter
        insetHairline: true
        cornerNotch: true
        sparkColor: root.protocol === "opencloud" ? root._steelBlue : root._safeChalk
        clip: true

        TapHandler { /* swallow backdrop tap */ }

        // Header
        Item {
            id: hdr
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: root.ui.navRowH + 10

            Text {
                anchors.left: parent.left
                anchors.leftMargin: root.ui.cardPad
                anchors.right: closeBtn.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: Strings.t("files.connect.title", Config.locale)
                color: Theme.chalkText
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(root.ui.titlePx)
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            InlayBadge {
                id: closeBtn
                anchors.right: parent.right
                anchors.rightMargin: root.ui.cardPad
                anchors.verticalCenter: parent.verticalCenter
                text: "×"
                fontPixelSize: Theme.px(root.ui.bodyPx)
                clickable: true
                onClicked: root.closeRequested()
            }

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Theme.hairlineInner
            }
        }

        Flickable {
            id: formFlick
            anchors.top: hdr.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: footBar.top
            contentWidth: width
            contentHeight: formCol.implicitHeight + root.ui.cardPad * 2
            clip: true
            boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds

            Column {
                id: formCol
                x: root.ui.cardPad
                y: root.ui.cardPad
                width: Math.max(0, formFlick.width - root.ui.cardPad * 2)
                spacing: 10

                // 4-protocol switcher
                SegmentedChoiceRow {
                    width: parent.width
                    currentValue: root.protocol
                    fontSize: Theme.px(root.ui.captionPx)
                    optionHeight: root.ui.controlH
                    options: [
                        { value: "opencloud", label: Strings.t("files.connect.proto.opencloud", Config.locale) },
                        { value: "sftp", label: Strings.t("files.connect.proto.sftp", Config.locale) },
                        { value: "smb", label: Strings.t("files.connect.proto.smb", Config.locale) },
                        { value: "webdav", label: Strings.t("files.connect.proto.webdav", Config.locale) }
                    ]
                    onSelected: function(v) {
                        root.protocol = String(v);
                        root.errorMsg = "";
                    }
                }

                // ---- OPENCLOUD ----
                Column {
                    visible: root.protocol === "opencloud"
                    width: parent.width
                    spacing: 10

                    Column {
                        width: parent.width
                        spacing: 4
                        Text {
                            width: parent.width
                            text: Strings.t("files.connect.url", Config.locale)
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.captionPx)
                            elide: Text.ElideRight
                        }
                        RecessedWell {
                            width: parent.width
                            height: root.ui.controlH + 4
                            clip: true
                            TextInput {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                verticalAlignment: TextInput.AlignVCenter
                                text: root.serverUrl
                                color: Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root.ui.bodyPx)
                                onTextEdited: root.serverUrl = text
                            }
                        }
                    }

                    SegmentedChoiceRow {
                        width: parent.width
                        title: Strings.t("files.opencloud.manageSync", Config.locale)
                        currentValue: root.syncMode
                        fontSize: Theme.px(root.ui.captionPx)
                        optionHeight: root.ui.controlH
                        options: [
                            { value: "virtual", label: "On-Demand" },
                            { value: "selective", label: "Two-Way Sync" }
                        ]
                        onSelected: function(v) { root.syncMode = String(v); }
                    }
                }

                // ---- SFTP ----
                Column {
                    visible: root.protocol === "sftp"
                    width: parent.width
                    spacing: 8

                    Text {
                        visible: root._sshHosts.length > 0
                        width: parent.width
                        text: Strings.t("files.connect.sshQuick", Config.locale)
                        color: Theme.flintTextMuted
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(root.ui.captionPx)
                        elide: Text.ElideRight
                    }

                    Flow {
                        visible: root._sshHosts.length > 0
                        width: parent.width
                        spacing: 6

                        Repeater {
                            model: root._sshHosts
                            delegate: InlayBadge {
                                required property var modelData
                                readonly property string aliasName: String((modelData && modelData.alias) || "")
                                text: aliasName
                                uppercase: false
                                fontPixelSize: Theme.px(root.ui.captionPx)
                                inactiveTextColor: root._safeChalk
                                borderColor: "#2E4635"
                                clickable: true
                                onClicked: {
                                    root.host = String((modelData && (modelData.hostName || modelData.alias)) || "");
                                    root.username = String((modelData && modelData.user) || "");
                                    root.port = (modelData && modelData.port) ? String(modelData.port) : "22";
                                }
                            }
                        }
                    }
                }

                // ---- HOST / PORT / USER / SHARE / PATH for SFTP & SMB ----
                Column {
                    visible: root.protocol === "sftp" || root.protocol === "smb"
                    width: parent.width
                    spacing: 8

                    Row {
                        width: parent.width
                        spacing: 6

                        Column {
                            width: Math.max(80, parent.width - 96)
                            spacing: 3
                            Text {
                                width: parent.width
                                text: Strings.t("files.connect.host", Config.locale)
                                color: Theme.flintTextMuted
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root.ui.captionPx)
                                elide: Text.ElideRight
                            }
                            RecessedWell {
                                width: parent.width
                                height: root.ui.controlH + 4
                                clip: true
                                TextInput {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    verticalAlignment: TextInput.AlignVCenter
                                    text: root.host
                                    color: Theme.chalkText
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(root.ui.bodyPx)
                                    onTextEdited: root.host = text
                                }
                            }
                        }

                        Column {
                            width: 90
                            spacing: 3
                            Text {
                                width: parent.width
                                text: Strings.t("files.connect.port", Config.locale)
                                color: Theme.flintTextMuted
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root.ui.captionPx)
                                elide: Text.ElideRight
                            }
                            RecessedWell {
                                width: parent.width
                                height: root.ui.controlH + 4
                                clip: true
                                TextInput {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    verticalAlignment: TextInput.AlignVCenter
                                    text: root.port
                                    color: Theme.chalkText
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(root.ui.bodyPx)
                                    onTextEdited: root.port = text
                                }
                            }
                        }
                    }

                    Column {
                        visible: root.protocol === "smb"
                        width: parent.width
                        spacing: 3
                        Text {
                            width: parent.width
                            text: Strings.t("files.connect.share", Config.locale)
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.captionPx)
                            elide: Text.ElideRight
                        }
                        RecessedWell {
                            width: parent.width
                            height: root.ui.controlH + 4
                            clip: true
                            TextInput {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                verticalAlignment: TextInput.AlignVCenter
                                text: root.shareName
                                color: Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root.ui.bodyPx)
                                onTextEdited: root.shareName = text
                            }
                        }
                    }

                    Column {
                        width: parent.width
                        spacing: 3
                        Text {
                            width: parent.width
                            text: Strings.t("files.connect.user", Config.locale)
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.captionPx)
                            elide: Text.ElideRight
                        }
                        RecessedWell {
                            width: parent.width
                            height: root.ui.controlH + 4
                            clip: true
                            TextInput {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                verticalAlignment: TextInput.AlignVCenter
                                text: root.username
                                color: Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root.ui.bodyPx)
                                onTextEdited: root.username = text
                            }
                        }
                    }

                    Column {
                        width: parent.width
                        spacing: 3
                        Text {
                            width: parent.width
                            text: Strings.t("files.connect.path", Config.locale)
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.captionPx)
                            elide: Text.ElideRight
                        }
                        RecessedWell {
                            width: parent.width
                            height: root.ui.controlH + 4
                            clip: true
                            TextInput {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                verticalAlignment: TextInput.AlignVCenter
                                text: root.remotePath
                                color: Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root.ui.bodyPx)
                                onTextEdited: root.remotePath = text
                            }
                        }
                    }
                }

                // ---- WEBDAV ----
                Column {
                    visible: root.protocol === "webdav"
                    width: parent.width
                    spacing: 8

                    Column {
                        width: parent.width
                        spacing: 3
                        Text {
                            width: parent.width
                            text: Strings.t("files.connect.url", Config.locale)
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.captionPx)
                            elide: Text.ElideRight
                        }
                        RecessedWell {
                            width: parent.width
                            height: root.ui.controlH + 4
                            clip: true
                            TextInput {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                verticalAlignment: TextInput.AlignVCenter
                                text: root.serverUrl
                                color: Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root.ui.bodyPx)
                                onTextEdited: root.serverUrl = text
                            }
                        }
                    }

                    Column {
                        width: parent.width
                        spacing: 3
                        Text {
                            width: parent.width
                            text: Strings.t("files.connect.password", Config.locale)
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.captionPx)
                            elide: Text.ElideRight
                        }
                        RecessedWell {
                            width: parent.width
                            height: root.ui.controlH + 4
                            clip: true
                            TextInput {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                verticalAlignment: TextInput.AlignVCenter
                                echoMode: TextInput.Password
                                text: root.password
                                color: Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root.ui.bodyPx)
                                onTextEdited: root.password = text
                            }
                        }
                    }
                }

                // Validation error
                Text {
                    visible: root.errorMsg.length > 0
                    width: parent.width
                    text: root.errorMsg
                    color: Theme.dangerOxide
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(root.ui.captionPx)
                    wrapMode: Text.Wrap
                }
            }
        }

        // Footer
        Rectangle {
            id: footBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: root.ui.controlH + 16
            color: Theme.flintWell

            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Theme.hairlineInner
            }

            Row {
                anchors.fill: parent
                anchors.leftMargin: root.ui.cardPad
                anchors.rightMargin: root.ui.cardPad
                spacing: 8

                InlayBadge {
                    id: secBadge
                    visible: root.width >= 400
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.protocol === "sftp" ? "KNOWN_HOSTS" : "SECRET SERVICE"
                    fontPixelSize: Theme.px(Math.max(9, root.ui.captionPx - 1))
                    inactiveFillColor: Theme.flintPlate
                    inactiveTextColor: root.protocol === "opencloud" ? root._steelBlue : root._safeChalk
                    borderColor: Theme.hairlineOuter
                }

                Item {
                    width: Math.max(0, parent.width - (secBadge.visible ? secBadge.implicitWidth + 8 : 0) - connectBtn.implicitWidth - 8)
                    height: 1
                }

                InlayBadge {
                    id: connectBtn
                    anchors.verticalCenter: parent.verticalCenter
                    height: root.ui.controlH
                    text: root.protocol === "opencloud"
                        ? Strings.t("files.opencloud.signIn", Config.locale)
                        : Strings.t("files.connect.btn", Config.locale)
                    active: true
                    activeFillColor: root.protocol === "opencloud" ? root._steelBlue : Theme.chalkSurface
                    activeTextColor: Theme.inkOnChalk
                    uppercase: false
                    fontPixelSize: Theme.px(root.ui.bodyPx)
                    clickable: true
                    onClicked: {
                        const form = {
                            serverUrl: root.serverUrl,
                            url: root.serverUrl,
                            syncMode: root.syncMode,
                            host: root.host,
                            port: root.port,
                            user: root.username,
                            share: root.shareName,
                            shareName: root.shareName,
                            path: root.remotePath,
                            remotePath: root.remotePath,
                            password: root.password,
                            saveToKeyring: root.saveToKeyring
                        };
                        const check = FilesAppModel.validateConnectInput(root.protocol, form);
                        if (!check.ok) {
                            root.errorMsg = Strings.t(check.errorKey, Config.locale);
                            return;
                        }
                        if (root.service) {
                            root.service.connectRemote(root.protocol, form, function() {});
                        }
                        root.closeRequested();
                    }
                }
            }
        }
    }
}
