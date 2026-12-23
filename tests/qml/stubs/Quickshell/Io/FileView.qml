// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

QtObject {
    id: root

    property string path: ""
    property bool watchChanges: false
    property bool printErrors: false
    property string _content: ""

    signal loaded()
    signal loadFailed(int error)
    signal fileChanged()

    function text() {
        return _content;
    }

    function reload() {
        if (!path || path.length === 0) {
            _content = "";
            loadFailed(1);
            return;
        }
        const xhr = new XMLHttpRequest();
        const url = path.indexOf("://") >= 0 ? path : ("file://" + path);
        xhr.open("GET", url, true);
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            if (xhr.status === 0 || xhr.status === 200) {
                root._content = String(xhr.responseText || "");
                root.loaded();
            } else {
                root._content = "";
                root.loadFailed(xhr.status);
            }
        };
        xhr.send();
    }
}
