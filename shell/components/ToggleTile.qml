import QtQuick
import "../core"

// Architectural Mineral chamfered Quick Settings toggle tile (chamferTR: true).
// OFF = flintPlate + muted label; ON = solid chalkSurface inlay + inkOnChalk + sparkAmber notch.
// Uses Qt6 TapHandler (ReleaseWithinBounds) + desktop-only HoverHandler.
Item {
    id: root

    property string title: ""
    property string subtitle: ""
    property string iconText: ""
    property bool checked: false
    property bool autoToggle: true
    property bool hasExpand: false

    signal toggled(bool nextChecked)
    signal expandClicked()

    implicitWidth: 180
    implicitHeight: 56

    readonly property bool _pressed: mainTap.pressed || expandTap.pressed
    readonly property color color: _fillColor
    readonly property color _fillColor: {
        if (checked) {
            return (mainTap.pressed || (!Profile.isTablet && mainHover.hovered))
                ? Theme.chalkText
                : Theme.chalkSurface;
        }
        return mainTap.pressed ? Theme.surfacePress : Theme.flintPlate;
    }

    ChamferSurface {
        id: plate
        anchors.fill: parent
        y: root._pressed ? 1 : 0
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: root._fillColor
        borderColor: root.checked ? Theme.chalkSurface : Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        cornerNotch: root.checked
        sparkColor: Theme.sparkAmber

        Behavior on y {
            NumberAnimation {
                duration: Theme.snapFastMs
                easing.type: Easing.OutCubic
            }
        }

        Row {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: root.hasExpand ? (Profile.isTablet ? 52 : 48) : 14
            spacing: 10

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.iconText
                color: root.checked ? Theme.inkOnChalk : Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: 18
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(40, parent.width - 34)
                spacing: 1

                Text {
                    width: parent.width
                    text: root.title
                    color: root.checked ? Theme.inkOnChalk : Theme.chalkText
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(13)
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    visible: root.subtitle.length > 0
                    width: parent.width
                    text: root.subtitle
                    color: root.checked ? Theme.inkOnChalk : Theme.flintTextMuted
                    opacity: root.checked ? 0.78 : 1.0
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.letterSpacing: 0.4
                    elide: Text.ElideRight
                }
            }
        }

        Item {
            id: mainArea
            objectName: "toggleTileMain"
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.right: root.hasExpand ? expandArea.left : parent.right

            HoverHandler {
                id: mainHover
                enabled: !Profile.isTablet
            }

            TapHandler {
                id: mainTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: {
                    const next = !root.checked;
                    if (root.autoToggle) {
                        root.checked = next;
                    }
                    root.toggled(next);
                }
            }
        }

        Item {
            id: expandArea
            objectName: "toggleTileExpand"
            visible: root.hasExpand
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Profile.isTablet ? 48 : 44

            Rectangle {
                anchors.fill: parent
                anchors.topMargin: 1
                anchors.bottomMargin: 1
                anchors.rightMargin: 1
                visible: expandTap.pressed || (!Profile.isTablet && expandHover.hovered)
                color: expandTap.pressed
                    ? (root.checked ? Theme.chalkText : Theme.surfacePress)
                    : Qt.rgba(Theme.chalkText.r, Theme.chalkText.g, Theme.chalkText.b, 0.08)
            }

            Rectangle {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: Math.round(parent.height * 0.56)
                color: root.checked
                    ? Qt.rgba(Theme.inkOnChalk.r, Theme.inkOnChalk.g, Theme.inkOnChalk.b, 0.24)
                    : Theme.hairlineOuter
            }

            Text {
                anchors.centerIn: parent
                text: "›"
                color: root.checked ? Theme.inkOnChalk : Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: 18
            }

            HoverHandler {
                id: expandHover
                enabled: !Profile.isTablet
            }

            TapHandler {
                id: expandTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: root.expandClicked()
            }
        }
    }
}
