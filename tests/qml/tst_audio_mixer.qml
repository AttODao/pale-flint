import QtQuick
import QtTest
import "../../shell/core/AudioMixerModel.js" as AudioMixer

TestCase {
    name: "AudioMixer"

    function test_volume_clamping_and_format() {
        compare(AudioMixer.clampStreamVolume(-0.4), 0.0);
        compare(AudioMixer.clampStreamVolume(0.0), 0.0);
        compare(AudioMixer.clampStreamVolume(0.65), 0.65);
        compare(AudioMixer.clampStreamVolume(1.5), 1.0);
        compare(AudioMixer.clampStreamVolume(NaN), 0.0);

        compare(AudioMixer.formatPercent(0.0), "0%");
        compare(AudioMixer.formatPercent(0.426), "43%");
        compare(AudioMixer.formatPercent(1.2), "100%");
    }

    function test_overdrive_max_volume_and_clamping() {
        compare(AudioMixer.resolveMaxVolume(false), 1.0);
        compare(AudioMixer.resolveMaxVolume(undefined), 1.0);
        compare(AudioMixer.resolveMaxVolume(true), 1.5);

        compare(AudioMixer.clampVolume(1.35, AudioMixer.resolveMaxVolume(false)), 1.0);
        compare(AudioMixer.clampVolume(1.35, AudioMixer.resolveMaxVolume(true)), 1.35);
        compare(AudioMixer.clampVolume(1.9, AudioMixer.resolveMaxVolume(true)), 1.5);
        compare(AudioMixer.clampVolume(-0.2, AudioMixer.resolveMaxVolume(true)), 0.0);
        compare(AudioMixer.clampVolume(NaN, AudioMixer.resolveMaxVolume(true)), 0.0);

        compare(AudioMixer.formatPercentWithCap(1.35, 1.0), "100%");
        compare(AudioMixer.formatPercentWithCap(1.35, 1.5), "135%");
        compare(AudioMixer.formatPercentWithCap(1.8, 1.5), "150%");
    }

    function test_title_fallback_chain() {
        compare(AudioMixer.deriveStreamTitle({
            properties: { "application.name": "Firefox", "media.name": "YouTube" },
            nickname: "nick",
            description: "desc",
            name: "raw"
        }), "Firefox");
        compare(AudioMixer.deriveStreamTitle({
            properties: { "media.name": "Music Stream" },
            nickname: "nick"
        }), "Music Stream");
        compare(AudioMixer.deriveStreamTitle({
            nickname: "MPV Player",
            description: "desc"
        }), "MPV Player");
        compare(AudioMixer.deriveStreamTitle({
            description: "Fallback Desc",
            name: "raw"
        }), "Fallback Desc");
        compare(AudioMixer.deriveStreamTitle({
            name: "raw-node"
        }), "raw-node");
        compare(AudioMixer.deriveStreamTitle({}), "Application");
        compare(AudioMixer.deriveStreamTitle(null), "Application");
    }

    function test_extract_playback_and_capture_streams() {
        const nodes = [
            {
                id: 10,
                isStream: false,
                isSink: true,
                name: "alsa_output.pci",
                audio: { volume: 0.8, muted: false }
            },
            {
                id: 22,
                isStream: true,
                isSink: false,
                properties: { "media.class": "Stream/Output/Audio", "application.name": "Spotify" },
                audio: { volume: 0.75, muted: false }
            },
            {
                id: 21,
                isStream: true,
                isSink: false,
                properties: { "media.class": "Stream/Output/Audio", "application.name": "Firefox" },
                audio: { volume: 1.4, muted: true }
            },
            // Duplicate id should be deduplicated
            {
                id: 21,
                isStream: true,
                isSink: false,
                properties: { "media.class": "Stream/Output/Audio", "application.name": "Firefox" },
                audio: { volume: 0.5, muted: false }
            },
            // Capture stream
            {
                id: 30,
                isStream: true,
                isSink: true,
                properties: { "media.class": "Stream/Input/Audio", "application.name": "OBS Studio" },
                audio: { volume: 1.0, muted: false }
            },
            // Playback stream without audio object should be skipped for playback
            {
                id: 40,
                isStream: true,
                isSink: false,
                properties: { "media.class": "Stream/Output/Audio", "application.name": "Broken" }
            }
        ];

        const playback = AudioMixer.extractStreams(nodes, "playback");
        compare(playback.length, 2);
        compare(playback[0].title, "Firefox");
        compare(playback[0].volume, 1.0);
        compare(playback[0].muted, true);
        compare(playback[0].percentText, "100%");
        compare(playback[1].title, "Spotify");
        compare(playback[1].volume, 0.75);
        compare(playback[1].muted, false);
        compare(playback[1].percentText, "75%");

        const capture = AudioMixer.extractStreams(nodes, "capture");
        compare(capture.length, 1);
        compare(capture[0].title, "OBS Studio");
        compare(capture[0].id, 30);
    }
}
