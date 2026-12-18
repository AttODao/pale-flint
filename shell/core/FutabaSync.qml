import QtQuick

QtObject {
    id: root

    // Target path for futaba's colors.conf (overridable via PALE_FLINT_FUTABA_COLORS or tests).
    property string outputPath: ""
    property bool enabled: Theme.syncFutaba
    property string lastWrittenContent: ""
    property int syncCount: 0

    // Optional atomic writer callback: function(path, content) -> bool.
    // Wired by shell.qml to Quickshell.Io.Process (mktemp + mv) at runtime;
    // falls back to XMLHttpRequest PUT for offscreen Qt tests.
    property var atomicWriter: null

    signal synced(string path, string content)

    readonly property string formattedContent: Theme.futabaColorsConf()

    onFormattedContentChanged: {
        if (enabled && outputPath.length > 0) {
            syncNow();
        }
    }

    onEnabledChanged: {
        if (enabled && outputPath.length > 0) {
            syncNow();
        }
    }

    onOutputPathChanged: {
        if (enabled && outputPath.length > 0) {
            syncNow();
        }
    }

    function syncNow() {
        if (!enabled || !outputPath || outputPath.length === 0) {
            return false;
        }
        var content = formattedContent;
        var ok = false;
        if (typeof atomicWriter === "function") {
            ok = !!atomicWriter(outputPath, content);
        } else {
            ok = _writeViaXhr(outputPath, content);
        }
        if (ok) {
            lastWrittenContent = content;
            syncCount += 1;
            synced(outputPath, content);
        }
        return ok;
    }

    function _writeViaXhr(path, content) {
        try {
            const xhr = new XMLHttpRequest();
            const url = path.indexOf("file://") === 0 ? path : ("file://" + path);
            xhr.open("PUT", url, false);
            xhr.send(content);
            return true;
        } catch (e) {
            return false;
        }
    }
}
