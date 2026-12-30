pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/Strings.js" as Strings
import "../../core/FilesAppModel.js" as FilesAppModel
import "../../components"

// Mineral v2 OpenCloud Public Share Link manager with server-enforced password protection.
Item {
    id: root

    property var service: null
    property var targetItem: null
    property var ui: FilesAppModel.uiMetrics(false)

    signal closeRequested()

    property string sharePermission: "view" // "view" | "edit" | "createOnly"
    property string sharePassword: _generatePassword()
    property string expiryChoice: "7" // "7" | "30" | "0"
    property string errorMsg: ""

    readonly property var _existingLinks: root.service ? ListUtil.toArray(root.service.shareLinks) : []
    readonly property int _cardW: Math.min(480, Math.max(260, root.width - 16))
    readonly property int _cardH: Math.min(540, Math.max(220, root.height - 16))
    readonly property color _steelBlue: "#8FB1D4"

    function _generatePassword() {
        const chars = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789";
        let out = "";
        for (let i = 0; i < 12; i++) {
            out += chars.charAt(Math.floor(Math.random() * chars.length));
        }
        return out;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.55)
        ForgivingTapHandler { onActivated: root.closeRequested() }
    }

    ChamferSurface {
        id: modalBox
        objectName: "filesShareModalCard"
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
        sparkColor: root._steelBlue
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
                text: Strings.t("files.share.title", Config.locale)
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

                // Target item summary
                RecessedWell {
                    width: parent.width
                    height: root.ui.controlH + 8
                    clip: true

                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        verticalAlignment: Text.AlignVCenter
                        text: root.targetItem ? String(root.targetItem.name || "item") : "OpenCloud Item"
                        color: root._steelBlue
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(root.ui.bodyPx)
                        elide: Text.ElideMiddle
                    }
                }

                // Permission segmented selector
                SegmentedChoiceRow {
                    width: parent.width
                    currentValue: root.sharePermission
                    fontSize: Theme.px(root.ui.captionPx)
                    optionHeight: root.ui.controlH
                    options: [
                        { value: "view", label: "View" },
                        { value: "edit", label: "Edit" },
                        { value: "createOnly", label: "Upload" }
                    ]
                    onSelected: function(v) { root.sharePermission = String(v); }
                }

                // Required password field + regenerate button
                Column {
                    width: parent.width
                    spacing: 4

                    Text {
                        width: parent.width
                        text: Strings.t("files.share.passwordLabel", Config.locale)
                        color: Theme.sparkAmber
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(root.ui.captionPx)
                        elide: Text.ElideRight
                    }

                    Row {
                        width: parent.width
                        spacing: 6

                        RecessedWell {
                            width: Math.max(80, parent.width - regenBtn.implicitWidth - 6)
                            height: root.ui.controlH + 4
                            clip: true

                            TextInput {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                verticalAlignment: TextInput.AlignVCenter
                                text: root.sharePassword
                                color: Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root.ui.bodyPx)
                                onTextEdited: {
                                    root.sharePassword = text;
                                    root.errorMsg = "";
                                }
                            }
                        }

                        InlayBadge {
                            id: regenBtn
                            anchors.verticalCenter: parent.verticalCenter
                            height: root.ui.controlH
                            text: Strings.t("files.share.regenerate", Config.locale)
                            uppercase: false
                            fontPixelSize: Theme.px(root.ui.captionPx)
                            clickable: true
                            onClicked: {
                                root.sharePassword = root._generatePassword();
                                root.errorMsg = "";
                            }
                        }
                    }
                }

                // Expiration selector
                SegmentedChoiceRow {
                    width: parent.width
                    title: Strings.t("files.share.expiryLabel", Config.locale)
                    currentValue: root.expiryChoice
                    fontSize: Theme.px(root.ui.captionPx)
                    optionHeight: root.ui.controlH
                    options: [
                        { value: "7", label: "7d" },
                        { value: "30", label: "30d" },
                        { value: "0", label: "Never" }
                    ]
                    onSelected: function(v) { root.expiryChoice = String(v); }
                }

                // Existing links list
                Repeater {
                    model: root._existingLinks

                    delegate: ChamferSurface {
                        id: linkRow
                        required property var modelData
                        readonly property string linkUrl: String((modelData && modelData.webUrl) || "")

                        width: formCol.width
                        height: root.ui.controlH + 10
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: Theme.flintPlate
                        borderColor: Theme.hairlineOuter

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            Text {
                                width: Math.max(0, parent.width - copyLinkBtn.implicitWidth - 6)
                                anchors.verticalCenter: parent.verticalCenter
                                text: linkRow.linkUrl
                                color: root._steelBlue
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root.ui.monoSmallPx)
                                elide: Text.ElideMiddle
                            }

                            InlayBadge {
                                id: copyLinkBtn
                                anchors.verticalCenter: parent.verticalCenter
                                text: Strings.t("files.share.copyLink", Config.locale)
                                uppercase: false
                                fontPixelSize: Theme.px(root.ui.captionPx)
                                clickable: true
                                onClicked: if (root.service) root.service.copyTextToClipboard(linkRow.linkUrl)
                            }
                        }
                    }
                }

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
                    id: protoBadge
                    visible: root.width >= 400
                    anchors.verticalCenter: parent.verticalCenter
                    text: "LIBREGRAPH SHARE"
                    fontPixelSize: Theme.px(Math.max(9, root.ui.captionPx - 1))
                    inactiveFillColor: Theme.flintPlate
                    inactiveTextColor: root._steelBlue
                    borderColor: "#33485E"
                }

                Item {
                    width: Math.max(0, parent.width - (protoBadge.visible ? protoBadge.implicitWidth + 8 : 0) - createBtn.implicitWidth - 8)
                    height: 1
                }

                InlayBadge {
                    id: createBtn
                    anchors.verticalCenter: parent.verticalCenter
                    height: root.ui.controlH
                    text: Strings.t("files.share.createBtn", Config.locale)
                    active: true
                    activeFillColor: Theme.sparkAmber
                    activeTextColor: Theme.inkOnChalk
                    uppercase: false
                    fontPixelSize: Theme.px(root.ui.bodyPx)
                    clickable: true
                    onClicked: {
                        const days = root.expiryChoice === "0" ? "" : root.expiryChoice;
                        const check = FilesAppModel.validateShareInput({
                            password: root.sharePassword,
                            expiresInDays: days
                        }, true);
                        if (!check.ok) {
                            root.errorMsg = Strings.t(check.errorKey, Config.locale);
                            return;
                        }
                        if (root.service && root.targetItem) {
                            root.service.createShareLink(
                                String(root.targetItem.driveId || "personal"),
                                String(root.targetItem.itemId || root.targetItem.id || ""),
                                root.sharePermission,
                                root.sharePassword,
                                Number(root.expiryChoice) || 0,
                                function() {}
                            );
                        }
                        root.closeRequested();
                    }
                }
            }
        }
    }
}
