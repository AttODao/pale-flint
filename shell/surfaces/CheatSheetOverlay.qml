pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../core/CheatSheetModel.js" as CheatSheetModel
import "../core/Strings.js" as Strings
import "../components"

// Architectural Mineral keybind, touch-gesture, hot-corner, and launcher-prefix
// cheat-sheet overlay (`pale-flint-ctl panel toggle help`, default SUPER + SLASH).
OverlayPanelWindow {
    id: root

    panelNamespace: "pale-flint-help"
    onDismissRequested: root.close()

    property int _cfgRev: 0

    Connections {
        target: Config
        function onReloaded() {
            root._cfgRev++;
        }
    }

    readonly property var sections: {
        void root._cfgRev;
        return CheatSheetModel.buildSections({
            tablet: Config.tablet,
            bar: Config.bar,
            launcher: Config.launcher
        }, Config.locale);
    }

    onVisibleChanged: {
        if (visible) {
            card.forceActiveFocus();
        }
    }

    ChamferSurface {
        id: card
        objectName: "cheatSheetCard"
        anchors.centerIn: parent
        width: Math.min(Profile.isTablet ? 900 : 840, Math.max(320, parent.width - (Profile.isTablet ? 36 : 48)))
        height: Math.min(Profile.isTablet ? 760 : 620, Math.max(300, parent.height - (Profile.isTablet ? 72 : 64)))
        chamferTL: false
        chamferTR: true
        chamferBL: true
        chamferBR: false
        chamferSize: Theme.chamferLg
        fillColor: Theme.flintBase
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true
        topSparkActive: true
        sparkColor: Theme.sparkAmber
        focus: true

        Keys.onEscapePressed: function(event) {
            root.close();
            event.accepted = true;
        }

        readonly property bool twoColumns: card.width >= 640
        readonly property real bodyWidth: Math.max(0, card.width - 36)
        readonly property real columnWidth: card.twoColumns
            ? Math.max(0, Math.floor((bodyWidth - 16) / 2))
            : bodyWidth

        // Header bar
        Item {
            id: headerBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 18
            height: headerRow.implicitHeight

            Row {
                id: headerRow
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 12

                Column {
                    width: Math.max(0, headerRow.width - closeBtn.width - headerRow.spacing)
                    spacing: 2

                    Text {
                        width: parent.width
                        text: Strings.t("helpBadge", Config.locale)
                        color: Theme.sparkAmber
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(10)
                        font.weight: Font.Bold
                        font.letterSpacing: 0.9
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        text: Strings.t("helpTitle", Config.locale)
                        color: Theme.chalkText
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(18)
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        text: Strings.t("helpSubtitle", Config.locale) + " · " + Strings.t("helpDismissHint", Config.locale)
                        color: Theme.flintTextMuted
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(11)
                        elide: Text.ElideRight
                    }
                }

                IconButton {
                    id: closeBtn
                    objectName: "cheatSheetCloseBtn"
                    anchors.verticalCenter: parent.verticalCenter
                    iconText: "󰅖"
                    variant: "tonal"
                    radius: Theme.chamferSm
                    buttonSize: Profile.isTablet ? 48 : 34
                    accessibleLabel: Strings.t("helpCloseAria", Config.locale)
                    onClicked: root.close()
                }
            }
        }

        Rectangle {
            id: headerDivider
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: headerBar.bottom
            anchors.topMargin: 12
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            height: 1
            color: Theme.hairlineOuter
        }

        component CheatSection: Column {
            id: secRoot
            property var sectionData: ({ title: "", subtitle: "", items: [] })
            spacing: 6

            Row {
                width: secRoot.width
                spacing: 8

                Text {
                    text: String(secRoot.sectionData.title || "")
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(11)
                    font.weight: Font.Bold
                    font.letterSpacing: 0.8
                }

                Text {
                    visible: String(secRoot.sectionData.subtitle || "").length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: String(secRoot.sectionData.subtitle || "")
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                }
            }

            RecessedWell {
                width: secRoot.width
                implicitHeight: itemsCol.implicitHeight + 12
                height: implicitHeight
                fillColor: Theme.flintWell

                Column {
                    id: itemsCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 6
                    spacing: 4

                    Text {
                        visible: !secRoot.sectionData.items || secRoot.sectionData.items.length === 0
                        width: parent.width
                        text: Strings.t("helpEmptySection", Config.locale)
                        color: Theme.flintTextMuted
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(11)
                        leftPadding: 6
                        topPadding: 4
                        bottomPadding: 4
                    }

                    Repeater {
                        model: secRoot.sectionData.items || []

                        delegate: Rectangle {
                            id: rowRect
                            required property var modelData
                            width: itemsCol.width
                            implicitHeight: Math.max(Profile.isTablet ? 34 : 26, rowContent.implicitHeight + 8)
                            height: implicitHeight
                            color: Theme.flintBase
                            border.width: 1
                            border.color: Theme.hairlineInner

                            Row {
                                id: rowContent
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 10

                                InlayBadge {
                                    id: keyBadge
                                    anchors.verticalCenter: parent.verticalCenter
                                    maxWidth: Math.max(64, Math.floor(rowContent.width * 0.48))
                                    text: String(rowRect.modelData.key || "")
                                    uppercase: false
                                    chamferSize: Theme.chamferSm
                                    fontPixelSize: Theme.px(10)
                                    horizontalPadding: 7
                                    verticalPadding: 2
                                    inactiveFillColor: Theme.flintPlate
                                    inactiveTextColor: Theme.chalkText
                                    borderColor: Theme.controlBorder
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(0, rowContent.width - keyBadge.width - rowContent.spacing)
                                    text: String(rowRect.modelData.description || "")
                                    color: Theme.flintTextMuted
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(11)
                                    wrapMode: Text.Wrap
                                }
                            }
                        }
                    }
                }
            }
        }

        Flickable {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: headerDivider.bottom
            anchors.bottom: parent.bottom
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            anchors.topMargin: 12
            anchors.bottomMargin: 16
            contentWidth: width
            contentHeight: contentFlow.implicitHeight
            clip: true
            boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds

            Grid {
                id: contentFlow
                width: parent.width
                columns: card.twoColumns ? 2 : 1
                columnSpacing: 16
                rowSpacing: 14

                CheatSection {
                    width: card.columnWidth
                    sectionData: root.sections.keybinds
                }

                Column {
                    width: card.columnWidth
                    spacing: 14

                    CheatSection {
                        width: parent.width
                        sectionData: root.sections.gestures
                    }

                    CheatSection {
                        width: parent.width
                        sectionData: root.sections.hotCorners
                    }

                    CheatSection {
                        width: parent.width
                        sectionData: root.sections.launcher
                    }
                }
            }
        }
    }
}
