.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

var COLOR_SCREEN = "#DC2626";
var COLOR_MIC = "#D97706";

// Evaluates active microphone capture streams and screen recording state.
// Priority: screen recording (#DC2626 red) > microphone capture (#D97706 amber).
function evaluatePrivacy(captureStreams, recordingActive) {
    var entries = [];
    var micActive = false;
    var screenActive = !!recordingActive;

    if (screenActive) {
        entries.push({
            kind: "screen",
            label: "Screen Recording"
        });
    }

    if (captureStreams && captureStreams.length > 0) {
        for (var i = 0; i < captureStreams.length; i++) {
            var s = captureStreams[i];
            if (!s) continue;
            if (s.muted === true) continue;
            var label = "";
            if (s.title && String(s.title).trim().length > 0) {
                label = String(s.title).trim();
            } else if (s.properties && s.properties["application.name"]) {
                label = String(s.properties["application.name"]).trim();
            } else if (s.name) {
                label = String(s.name).trim();
            } else {
                label = "Microphone";
            }
            micActive = true;
            entries.push({
                kind: "mic",
                label: label
            });
        }
    }

    var active = screenActive || micActive;
    var dotColor = screenActive ? COLOR_SCREEN : (micActive ? COLOR_MIC : "");

    return {
        active: active,
        micActive: micActive,
        screenActive: screenActive,
        dotColor: dotColor,
        entries: entries
    };
}
