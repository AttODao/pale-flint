.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

.import "ListUtil.js" as ListUtil

// Shared desktop app identity normalization, aliasing, and 5-stage matching.
// Used by AppLaunchModel.js, AppRegistry.qml, and DockController.qml.

function stripDesktop(s) {
    return String(s || "").trim().toLowerCase().replace(/\.desktop$/, "");
}

function stem(s) {
    var cleaned = stripDesktop(s);
    var parts = cleaned.split(".");
    return parts.length > 0 ? parts[parts.length - 1] : cleaned;
}

function execBasename(execStr) {
    var tokens = String(execStr || "").trim().split(/\s+/);
    for (var i = 0; i < tokens.length; i++) {
        var tok = tokens[i].replace(/^["']|["']$/g, "");
        if (!tok || tok === "env" || tok.indexOf("=") > 0) continue;
        var slash = tok.lastIndexOf("/");
        return (slash >= 0 ? tok.slice(slash + 1) : tok).toLowerCase();
    }
    return "";
}

function expandAliases(key, includeStem) {
    var cleaned = stripDesktop(key);
    var keyStem = stem(key);
    var out = [];

    function addUnique(val) {
        var s = stripDesktop(val);
        if (!s) return;
        for (var i = 0; i < out.length; i++) {
            if (out[i] === s) return;
        }
        out.push(s);
    }

    addUnique(cleaned);
    if (includeStem) {
        addUnique(keyStem);
    }
    if (cleaned === "footclient" || keyStem === "footclient") {
        addUnique("foot");
        addUnique("org.codeberg.dnkl.foot");
        addUnique("org.codeberg.dnkl.footclient");
    } else if (cleaned === "foot" || keyStem === "foot") {
        addUnique("footclient");
        addUnique("org.codeberg.dnkl.foot");
        addUnique("org.codeberg.dnkl.footclient");
    }
    return out;
}

// 5-stage app lookup across an installed apps list:
// 1. Exact ID match
// 2. Case-insensitive / .desktop-stripped ID match
// 3. startupWMClass / startupClass match (stripped or stem)
// 4. Lowercase stem match (e.g. dev.zed.Zed <-> zed)
// 5. Binary basename of execString match (stripped or stem)
function matchApp(appId, installedApps) {
    var apps = ListUtil.toArray(installedApps);
    if (apps.length === 0) return null;
    var key = String(appId || "").trim();
    if (!key) return null;
    var stripped = stripDesktop(key);
    var keyStem = stem(key);

    for (var i = 0; i < apps.length; i++) {
        var a1 = apps[i];
        if (a1 && String(a1.id || "") === key) return a1;
    }
    for (var j = 0; j < apps.length; j++) {
        var a2 = apps[j];
        if (a2 && stripDesktop(a2.id) === stripped) return a2;
    }
    for (var k = 0; k < apps.length; k++) {
        var a3 = apps[k];
        if (!a3) continue;
        var wm = stripDesktop(a3.startupWMClass || a3.startupClass || "");
        if (wm && (wm === stripped || stem(wm) === keyStem)) return a3;
    }
    for (var m = 0; m < apps.length; m++) {
        var a4 = apps[m];
        if (a4 && stem(a4.id) === keyStem) return a4;
    }
    for (var n = 0; n < apps.length; n++) {
        var a5 = apps[n];
        if (!a5) continue;
        var bin = execBasename(a5.execString);
        if (bin && (bin === stripped || bin === keyStem)) return a5;
    }
    return null;
}
