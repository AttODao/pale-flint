// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

Scope {
    id: root

    readonly property var activePlayer: {
        const model = Mpris.players;
        if (!model || !model.values || model.values.length === 0) {
            return null;
        }
        const list = model.values;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].isPlaying) {
                return list[i];
            }
        }
        return list[0] || null;
    }

    readonly property bool hasPlayer: activePlayer !== null
    readonly property bool isPlaying: !!(activePlayer && activePlayer.isPlaying)
    readonly property string identity: activePlayer ? String(activePlayer.identity || "") : ""
    readonly property string trackTitle: activePlayer ? String(activePlayer.trackTitle || "") : ""
    readonly property string trackArtist: activePlayer ? String(activePlayer.trackArtist || "") : ""
    readonly property string trackAlbum: activePlayer ? String(activePlayer.trackAlbum || "") : ""
    readonly property string trackArtUrl: activePlayer ? String(activePlayer.trackArtUrl || "") : ""
    readonly property bool canTogglePlaying: !!(activePlayer && activePlayer.canTogglePlaying)
    readonly property bool canGoNext: !!(activePlayer && activePlayer.canGoNext)
    readonly property bool canGoPrevious: !!(activePlayer && activePlayer.canGoPrevious)

    signal osdRequested(string icon, string label, real value, bool muted, bool showBar)

    function togglePlaying() {
        if (!activePlayer) return;
        const willPlay = !activePlayer.isPlaying;
        if (activePlayer.canTogglePlaying) {
            activePlayer.togglePlaying();
        } else if (willPlay && activePlayer.canPlay) {
            activePlayer.play();
        } else if (!willPlay && activePlayer.canPause) {
            activePlayer.pause();
        }
        const title = trackTitle || identity || "Media";
        osdRequested(willPlay ? "󰐊" : "󰏤", title, 0, false, false);
    }

    function next() {
        if (!activePlayer || !activePlayer.canGoNext) return;
        activePlayer.next();
        osdRequested("󰒭", trackTitle || "Next", 0, false, false);
    }

    function previous() {
        if (!activePlayer || !activePlayer.canGoPrevious) return;
        activePlayer.previous();
        osdRequested("󰒮", trackTitle || "Previous", 0, false, false);
    }

    function handleAction(action) {
        if (action === "toggle") {
            togglePlaying();
        } else if (action === "next") {
            next();
        } else if (action === "prev") {
            previous();
        }
    }
}
