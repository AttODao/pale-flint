import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import "../core/AudioMixerModel.js" as MixerModel

Scope {
    id: root

    readonly property var defaultSink: Pipewire.defaultAudioSink
    readonly property var defaultSource: Pipewire.defaultAudioSource

    readonly property var _allNodes: (Pipewire.nodes && Pipewire.nodes.values) ? Pipewire.nodes.values : []
    readonly property var _streamNodes: {
        const out = [];
        const vals = _allNodes;
        for (let i = 0; i < vals.length; i++) {
            const node = vals[i];
            if (node && node.isStream) {
                out.push(node);
            }
        }
        return out;
    }

    // Track default sink/source and active stream nodes so their .audio properties stay live-bound.
    PwObjectTracker {
        objects: {
            const list = [];
            if (Pipewire.defaultAudioSink) list.push(Pipewire.defaultAudioSink);
            if (Pipewire.defaultAudioSource) list.push(Pipewire.defaultAudioSource);
            const streams = root._streamNodes;
            for (let i = 0; i < streams.length; i++) {
                list.push(streams[i]);
            }
            return list;
        }
    }

    readonly property var appStreams: MixerModel.extractStreams(_allNodes, "playback")
    readonly property var captureStreams: MixerModel.extractStreams(_allNodes, "capture")

    readonly property real volume: (defaultSink && defaultSink.audio && !isNaN(defaultSink.audio.volume))
        ? Math.max(0, Math.min(1.5, defaultSink.audio.volume))
        : 0.0
    readonly property bool muted: !!(defaultSink && defaultSink.audio && defaultSink.audio.muted)
    readonly property string sinkName: defaultSink
        ? String(defaultSink.nickname || defaultSink.description || defaultSink.name || "Audio")
        : "Audio"

    readonly property real sourceVolume: (defaultSource && defaultSource.audio && !isNaN(defaultSource.audio.volume))
        ? Math.max(0, Math.min(1.5, defaultSource.audio.volume))
        : 0.0
    readonly property bool sourceMuted: !!(defaultSource && defaultSource.audio && defaultSource.audio.muted)

    readonly property var sinks: {
        const out = [];
        const model = Pipewire.nodes;
        if (!model || !model.values) return out;
        const vals = model.values;
        for (let i = 0; i < vals.length; i++) {
            const node = vals[i];
            if (node && node.isSink && !node.isStream && node.audio) {
                out.push(node);
            }
        }
        return out;
    }

    signal osdRequested(string icon, string label, real value, bool muted, bool showBar)

    function _volumeIcon(vol, isMuted) {
        if (isMuted || vol <= 0.001) return "󰝟";
        if (vol < 0.35) return "󰕿";
        if (vol < 0.7) return "󰖀";
        return "󰕾";
    }

    function setVolume(nextVal) {
        const clamped = Math.max(0.0, Math.min(1.0, nextVal));
        if (defaultSink && defaultSink.audio) {
            defaultSink.audio.volume = clamped;
            if (defaultSink.audio.muted && clamped > 0) {
                defaultSink.audio.muted = false;
            }
        }
        osdRequested(_volumeIcon(clamped, false), Math.round(clamped * 100) + "%", clamped, false, true);
    }

    function stepVolume(delta) {
        setVolume(volume + delta);
    }

    function toggleMute() {
        let nextMuted = !muted;
        if (defaultSink && defaultSink.audio) {
            defaultSink.audio.muted = nextMuted;
        }
        osdRequested(_volumeIcon(volume, nextMuted), nextMuted ? "Muted" : (Math.round(volume * 100) + "%"), volume, nextMuted, true);
    }

    function toggleMicMute() {
        let nextMuted = !sourceMuted;
        if (defaultSource && defaultSource.audio) {
            defaultSource.audio.muted = nextMuted;
        }
        osdRequested(nextMuted ? "󰍭" : "󰍬", nextMuted ? "Mic muted" : "Mic on", sourceVolume, nextMuted, false);
    }

    function setDefaultSink(node) {
        if (node) {
            Pipewire.preferredDefaultAudioSink = node;
        }
    }

    function setStreamVolume(node, value) {
        const clamped = MixerModel.clampStreamVolume(value);
        if (node && node.audio) {
            node.audio.volume = clamped;
            if (node.audio.muted && clamped > 0) {
                node.audio.muted = false;
            }
        }
    }

    function toggleStreamMute(node) {
        if (node && node.audio) {
            node.audio.muted = !node.audio.muted;
        }
    }

    function handleAction(action) {
        if (action === "up") {
            stepVolume(0.05);
        } else if (action === "down") {
            stepVolume(-0.05);
        } else if (action === "mute") {
            toggleMute();
        } else if (action === "mic-mute") {
            toggleMicMute();
        }
    }
}
