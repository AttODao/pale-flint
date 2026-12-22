// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Effects
import "../core"

// Reusable chamfered square user avatar (Architectural Mineral design).
// Resolves explicit avatarPath -> ~/.face -> /var/lib/AccountsService/icons/<username>
// -> /home/<username>/.face, falling back cleanly to a mineral initial monogram.
Item {
    id: root

    property string avatarPath: ""
    property string username: ""
    property string homeDir: ""
    property int avatarSize: 68
    property bool allowSystemFallback: true
    property bool showCornerNotch: false

    readonly property var candidatePaths: {
        const list = [];
        const seen = {};
        function pushPath(raw) {
            const s = String(raw || "").trim();
            if (s.length === 0) return;
            const expanded = Config.expandHome(s);
            if (expanded.length === 0 || seen[expanded]) return;
            seen[expanded] = true;
            list.push(expanded);
        }

        if (avatarPath && avatarPath.trim().length > 0) {
            pushPath(avatarPath);
        }
        const h = (homeDir && homeDir.trim().length > 0) ? homeDir.trim() : Config.homeDir;
        if (h && h.length > 0) {
            pushPath(h + "/.face");
        }
        const u = String(username || "").trim();
        if (allowSystemFallback && u.length > 0 && u.indexOf("/") === -1) {
            pushPath("/var/lib/AccountsService/icons/" + u);
            pushPath("/home/" + u + "/.face");
        }
        return list;
    }

    property int _candidateIndex: 0

    readonly property string activeSource: {
        if (_candidateIndex < 0 || _candidateIndex >= candidatePaths.length) {
            return "";
        }
        const p = candidatePaths[_candidateIndex];
        if (!p || p.length === 0) return "";
        if (p.indexOf("file://") === 0 || p.indexOf("qrc:/") === 0 || p.indexOf("image://") === 0) {
            return p;
        }
        return "file://" + p;
    }

    readonly property bool imageReady: avatarImg.status === Image.Ready
    readonly property string initialGlyph: {
        const u = String(username || "").trim();
        return u.length > 0 ? u.charAt(0).toUpperCase() : "A";
    }

    onCandidatePathsChanged: {
        _candidateIndex = 0;
    }

    implicitWidth: avatarSize
    implicitHeight: avatarSize
    width: avatarSize
    height: avatarSize

    // Fallback chamfered mineral initial monogram.
    ChamferSurface {
        objectName: "userAvatarFallback"
        anchors.fill: parent
        chamferTL: true
        chamferTR: true
        chamferBL: true
        chamferBR: true
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintPlate
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        cornerNotch: root.showCornerNotch
        sparkColor: Theme.sparkAmber
        visible: !root.imageReady

        Text {
            anchors.centerIn: parent
            text: root.initialGlyph
            color: Theme.chalkText
            font.family: Theme.fontMono
            font.pixelSize: Math.max(12, Math.round(root.avatarSize * 0.36))
            font.weight: Font.DemiBold
        }
    }

    Image {
        id: avatarImg
        anchors.fill: parent
        source: root.activeSource
        fillMode: Image.PreserveAspectCrop
        smooth: true
        asynchronous: true
        visible: false
        onStatusChanged: {
            if (status === Image.Error && root._candidateIndex + 1 < root.candidatePaths.length) {
                root._candidateIndex = root._candidateIndex + 1;
            }
        }
    }

    ChamferSurface {
        id: chamferMask
        anchors.fill: parent
        chamferTL: true
        chamferTR: true
        chamferBL: true
        chamferBR: true
        chamferSize: Theme.chamferMd
        fillColor: "#ffffff"
        borderWidth: 0
        visible: false
        layer.enabled: true
    }

    MultiEffect {
        anchors.fill: parent
        source: avatarImg
        blurEnabled: false
        maskEnabled: true
        maskSource: chamferMask
        visible: root.imageReady
    }

    // 1px outer architectural frame + optional sparkAmber notch around photo avatar.
    ChamferSurface {
        objectName: "userAvatarFrame"
        anchors.fill: parent
        chamferTL: true
        chamferTR: true
        chamferBL: true
        chamferBR: true
        chamferSize: Theme.chamferMd
        fillColor: "transparent"
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        cornerNotch: root.showCornerNotch
        sparkColor: Theme.sparkAmber
        visible: root.imageReady
    }
}
