// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io

// Supervised long-running helper daemon with standardized PATH-first then ./helpers/<name>
// binary resolution, exponential backoff retry, and once-per-transition logging.
Scope {
    id: root

    property bool active: false
    property string serviceName: "Daemon"
    property string binName: ""
    property string fallbackPath: ""
    property bool available: false
    property string lastError: ""
    property int maxRetries: 8
    property var backoffDelaysMs: [2000, 4000, 8000, 16000, 30000]
    property bool _loggedRunning: false
    property bool _loggedFailure: false
    property int _retryCount: 0

    readonly property bool running: proc.running

    signal lineReceived(string line)

    function markHealthy(logMessage) {
        available = true;
        lastError = "";
        _retryCount = 0;
        retryTimer.stop();
        if (!_loggedRunning) {
            _loggedRunning = true;
            _loggedFailure = false;
            console.log(logMessage || ("pale-flint: " + serviceName + " active"));
        }
    }

    function _handleExit(code) {
        available = false;
        if (active && code !== 0) {
            lastError = (fallbackPath ? fallbackPath.replace(/^\.\/helpers\//, "") : binName) + " exited (" + code + ")";
            if (!_loggedFailure) {
                _loggedFailure = true;
                _loggedRunning = false;
                console.warn("pale-flint: " + serviceName + " unavailable (" + lastError + ")");
            }
            if (code !== 127 && _retryCount < maxRetries && backoffDelaysMs.length > 0) {
                const idx = Math.min(_retryCount, backoffDelaysMs.length - 1);
                retryTimer.interval = backoffDelaysMs[idx];
                _retryCount += 1;
                retryTimer.restart();
            }
        }
    }

    onActiveChanged: {
        if (!active) {
            retryTimer.stop();
            _retryCount = 0;
            available = false;
        }
    }

    Timer {
        id: retryTimer
        repeat: false
        onTriggered: {
            if (root.active && !proc.running) {
                proc.running = true;
            }
        }
    }

    Process {
        id: proc
        running: root.active && root.binName.length > 0
        command: [
            "sh", "-c",
            "if command -v \"$1\" >/dev/null 2>&1; then exec \"$1\"; " +
            "elif [ -n \"$2\" ] && [ -x \"$2\" ]; then exec \"$2\"; " +
            "else exit 127; fi",
            "sh", root.binName, root.fallbackPath
        ]
        stdout: SplitParser {
            onRead: function(line) {
                root.lineReceived(line);
            }
        }
        onExited: function(code) {
            root._handleExit(code);
        }
    }
}
