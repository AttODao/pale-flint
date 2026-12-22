// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"

// Compact MPRIS cluster sized to embed inside SteppedCenterIsland.
// Collapses cleanly when no player is active.
Item {
    id: root

    property var mprisService: null
    property int maxTitleWidth: 112
    property real progress: -1

    signal prevClicked()
    signal playPauseClicked()
    signal nextClicked()

    readonly property bool hasPlayer: !!(mprisService && mprisService.hasPlayer)
    readonly property bool isPlaying: !!(mprisService && mprisService.isPlaying)
    readonly property bool canPrev: !mprisService || mprisService.canGoPrevious !== false
    readonly property bool canNext: !mprisService || mprisService.canGoNext !== false
    readonly property string trackLabel: {
        if (!mprisService) return "";
        const title = String(mprisService.trackTitle || "").trim();
        if (title.length > 0) return title.toUpperCase();
        const id = String(mprisService.identity || "").trim();
        return id.length > 0 ? id.toUpperCase() : "MEDIA";
    }
    readonly property string artUrl: mprisService ? String(mprisService.trackArtUrl || "") : ""
    readonly property real resolvedProgress: {
        if (progress >= 0) {
            return Math.max(0, Math.min(1, progress));
        }
        if (mprisService && mprisService.progress !== undefined) {
            const p = Number(mprisService.progress);
            if (!isNaN(p) && isFinite(p)) return Math.max(0, Math.min(1, p));
        }
        const player = mprisService ? mprisService.activePlayer : null;
        if (player && player.length > 0 && player.position >= 0) {
            return Math.max(0, Math.min(1, Number(player.position) / Number(player.length)));
        }
        return 0;
    }

    visible: hasPlayer
    implicitWidth: hasPlayer ? (row.implicitWidth + 4) : 0
    implicitHeight: hasPlayer ? (Profile.isTablet ? 48 : 32) : 0

    function _triggerPrev() {
        if (!root.canPrev) return;
        root.prevClicked();
        if (root.mprisService && typeof root.mprisService.previous === "function") {
            root.mprisService.previous();
        }
    }

    function _triggerPlayPause() {
        root.playPauseClicked();
        if (root.mprisService && typeof root.mprisService.togglePlaying === "function") {
            root.mprisService.togglePlaying();
        }
    }

    function _triggerNext() {
        if (!root.canNext) return;
        root.nextClicked();
        if (root.mprisService && typeof root.mprisService.next === "function") {
            root.mprisService.next();
        }
    }

    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        spacing: 6

        // 22x22 square album art thumbnail with 1px architectural border.
        Rectangle {
            objectName: "mediaMiniArt"
            anchors.verticalCenter: parent.verticalCenter
            width: 22
            height: 22
            radius: 0
            color: Theme.flintWell
            border.width: Theme.borderWidth
            border.color: Theme.hairlineOuter
            clip: true

            Image {
                id: artImg
                anchors.fill: parent
                anchors.margins: 1
                source: root.artUrl
                fillMode: Image.PreserveAspectCrop
                smooth: true
                visible: root.artUrl.length > 0 && status === Image.Ready
            }

            Text {
                anchors.centerIn: parent
                visible: !artImg.visible
                text: "󰎆"
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: 11
            }
        }

        Text {
            objectName: "mediaMiniTitle"
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, root.maxTitleWidth)
            text: root.trackLabel
            color: Theme.chalkText
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(10)
            font.weight: Font.Medium
            font.letterSpacing: 0.8
            elide: Text.ElideRight
            maximumLineCount: 1
        }

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: Profile.isTablet ? 6 : 4

            Rectangle {
                id: prevBtn
                objectName: "mediaMiniPrev"
                width: Profile.isTablet ? 44 : 26
                height: Profile.isTablet ? 44 : 26
                radius: 0
                enabled: root.canPrev
                activeFocusOnTab: root.visible && root.canPrev
                color: prevTap.pressed
                    ? Theme.surfacePress
                    : ((!Profile.isTablet && prevHover.hovered) ? Theme.surfaceHigh : "transparent")
                border.width: prevBtn.activeFocus ? 2 : 0
                border.color: Theme.focusRing
                Accessible.role: Accessible.Button
                Accessible.name: "前の曲"

                Keys.onReturnPressed: function(event) { root._triggerPrev(); event.accepted = true; }
                Keys.onEnterPressed: function(event) { root._triggerPrev(); event.accepted = true; }
                Keys.onSpacePressed: function(event) { root._triggerPrev(); event.accepted = true; }

                Text {
                    anchors.centerIn: parent
                    text: "󰒮"
                    color: root.canPrev ? Theme.chalkText : Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: 11
                }

                HoverHandler {
                    id: prevHover
                    enabled: !Profile.isTablet && root.canPrev
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    id: prevTap
                    enabled: root.canPrev
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: root._triggerPrev()
                }
            }

            Rectangle {
                id: playBtn
                objectName: "mediaMiniPlayPause"
                width: Profile.isTablet ? 44 : 26
                height: Profile.isTablet ? 44 : 26
                radius: 0
                activeFocusOnTab: root.visible
                color: playTap.pressed
                    ? Theme.surfacePress
                    : ((!Profile.isTablet && playHover.hovered) ? Theme.surfaceHigh : "transparent")
                border.width: playBtn.activeFocus ? 2 : 0
                border.color: Theme.focusRing
                Accessible.role: Accessible.Button
                Accessible.name: "再生 / 一時停止"

                Keys.onReturnPressed: function(event) { root._triggerPlayPause(); event.accepted = true; }
                Keys.onEnterPressed: function(event) { root._triggerPlayPause(); event.accepted = true; }
                Keys.onSpacePressed: function(event) { root._triggerPlayPause(); event.accepted = true; }

                Text {
                    anchors.centerIn: parent
                    text: root.isPlaying ? "󰏤" : "󰐊"
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: 11
                }

                HoverHandler {
                    id: playHover
                    enabled: !Profile.isTablet
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    id: playTap
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: root._triggerPlayPause()
                }
            }

            Rectangle {
                id: nextBtn
                objectName: "mediaMiniNext"
                width: Profile.isTablet ? 44 : 26
                height: Profile.isTablet ? 44 : 26
                radius: 0
                enabled: root.canNext
                activeFocusOnTab: root.visible && root.canNext
                color: nextTap.pressed
                    ? Theme.surfacePress
                    : ((!Profile.isTablet && nextHover.hovered) ? Theme.surfaceHigh : "transparent")
                border.width: nextBtn.activeFocus ? 2 : 0
                border.color: Theme.focusRing
                Accessible.role: Accessible.Button
                Accessible.name: "次の曲"

                Keys.onReturnPressed: function(event) { root._triggerNext(); event.accepted = true; }
                Keys.onEnterPressed: function(event) { root._triggerNext(); event.accepted = true; }
                Keys.onSpacePressed: function(event) { root._triggerNext(); event.accepted = true; }

                Text {
                    anchors.centerIn: parent
                    text: "󰒭"
                    color: root.canNext ? Theme.chalkText : Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: 11
                }

                HoverHandler {
                    id: nextHover
                    enabled: !Profile.isTablet && root.canNext
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    id: nextTap
                    enabled: root.canNext
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: root._triggerNext()
                }
            }
        }
    }

    // 2px Amber Spark bottom progress track with square playhead tick.
    Item {
        id: progressTrack
        objectName: "mediaMiniProgress"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 4

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Theme.sparkLineWidth
            color: Theme.controlBorder
            radius: 0
        }

        Rectangle {
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            width: Math.round(parent.width * root.resolvedProgress)
            height: Theme.sparkLineWidth
            color: Theme.sparkAmber
            radius: 0
        }

        Rectangle {
            visible: root.resolvedProgress > 0 && parent.width > 4
            x: Math.max(0, Math.min(parent.width - 4, Math.round(parent.width * root.resolvedProgress) - 2))
            anchors.bottom: parent.bottom
            width: 4
            height: 4
            radius: 0
            color: Theme.chalkSurface
        }
    }
}
