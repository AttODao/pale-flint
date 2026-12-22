.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure launcher query parsing, fuzzy ranking, and safe arithmetic evaluator.
// Zero eval() / Function() usage; deterministic and unit-tested.

function parseQuery(rawQuery, forcedMode) {
    var text = String(rawQuery || "");
    var trimmedLeft = text.replace(/^\s+/, "");
    var fallbackMode = forcedMode || "apps";

    if (trimmedLeft === "/emo" || trimmedLeft.indexOf("/emo ") === 0) {
        return {
            mode: "emoji",
            prefix: "/emo",
            term: trimmedLeft.slice(4).trim()
        };
    }
    if (trimmedLeft === "/svc" || trimmedLeft.indexOf("/svc ") === 0) {
        return {
            mode: "svc",
            prefix: "/svc",
            term: trimmedLeft.slice(4).trim()
        };
    }
    if (trimmedLeft === "=" || trimmedLeft.indexOf("=") === 0) {
        return {
            mode: "calc",
            prefix: "=",
            term: trimmedLeft.slice(1).trim()
        };
    }
    return {
        mode: fallbackMode,
        prefix: "",
        term: text.trim()
    };
}

function _isWordBoundary(str, idx) {
    if (idx <= 0) return true;
    var prev = str.charAt(idx - 1);
    return prev === " " || prev === "-" || prev === "_" || prev === "." || prev === "/";
}

function fuzzyScore(query, target) {
    var q = String(query || "").trim().toLowerCase();
    var t = String(target || "").toLowerCase();
    if (q.length === 0) return 1;
    if (t.length === 0 || q.length > t.length) return 0;

    if (t === q) return 1000;
    if (t.indexOf(q) === 0) {
        return 850 - Math.min(200, t.length - q.length);
    }

    var subIdx = t.indexOf(q);
    if (subIdx >= 0) {
        var boundaryBonus = _isWordBoundary(t, subIdx) ? 90 : 0;
        return 600 + boundaryBonus - Math.min(150, subIdx * 3);
    }

    var score = 0;
    var qi = 0;
    var consecutive = 0;
    for (var ti = 0; ti < t.length && qi < q.length; ti++) {
        if (t.charAt(ti) === q.charAt(qi)) {
            consecutive += 1;
            score += 18 + consecutive * 10;
            if (_isWordBoundary(t, ti)) {
                score += 22;
            }
            if (qi === 0) {
                score += Math.max(0, 20 - ti * 2);
            }
            qi += 1;
        } else {
            consecutive = 0;
        }
    }

    if (qi < q.length) return 0;
    return Math.max(1, score - Math.min(80, t.length - q.length));
}

function rankApps(apps, query, usageMap) {
    if (!apps || !apps.length) return [];
    var q = String(query || "").trim();
    var usage = usageMap || {};
    var results = [];

    for (var i = 0; i < apps.length; i++) {
        var app = apps[i];
        if (!app || app.noDisplay) continue;

        var id = String(app.id || "");
        var name = String(app.name || id);
        var genericName = String(app.genericName || "");
        var comment = String(app.comment || "");
        var keywords = Array.isArray(app.keywords) ? app.keywords.join(" ") : String(app.keywords || "");

        var score = 0;
        if (q.length === 0) {
            score = 10 + (app.pinned ? 30 : 0);
        } else {
            var sName = fuzzyScore(q, name);
            var sId = Math.round(fuzzyScore(q, id) * 0.85);
            var sGeneric = Math.round(fuzzyScore(q, genericName) * 0.75);
            var sMeta = Math.round(fuzzyScore(q, comment + " " + keywords) * 0.55);
            score = Math.max(sName, sId, sGeneric, sMeta);
            if (score <= 0) continue;
        }

        var count = Number(usage[id] || 0);
        if (!isNaN(count) && count > 0) {
            score += Math.min(120, count * 15);
        }

        results.push({
            app: app,
            score: score,
            sortName: name.toLowerCase()
        });
    }

    results.sort(function(a, b) {
        if (b.score !== a.score) return b.score - a.score;
        if (a.sortName < b.sortName) return -1;
        if (a.sortName > b.sortName) return 1;
        return 0;
    });

    var out = [];
    for (var j = 0; j < results.length; j++) {
        out.push(results[j].app);
    }
    return out;
}

function searchEmojis(emojis, query, limit) {
    if (!emojis || !emojis.length) return [];
    var q = String(query || "").trim();
    var maxItems = (typeof limit === "number" && limit > 0) ? limit : 48;
    var scored = [];

    for (var i = 0; i < emojis.length; i++) {
        var item = emojis[i];
        if (!item || !item.char) continue;
        if (q.length === 0) {
            scored.push({ item: item, score: 1, index: i });
            continue;
        }
        var kw = Array.isArray(item.keywords) ? item.keywords.join(" ") : String(item.keywords || "");
        var s = Math.max(
            fuzzyScore(q, item.name || ""),
            Math.round(fuzzyScore(q, kw) * 0.9),
            Math.round(fuzzyScore(q, item.category || "") * 0.6),
            item.char === q ? 1000 : 0
        );
        if (s > 0) {
            scored.push({ item: item, score: s, index: i });
        }
    }

    scored.sort(function(a, b) {
        if (b.score !== a.score) return b.score - a.score;
        return a.index - b.index;
    });

    var out = [];
    var count = Math.min(maxItems, scored.length);
    for (var j = 0; j < count; j++) {
        out.push(scored[j].item);
    }
    return out;
}

function searchUnits(units, query, limit) {
    if (!units || !units.length) return [];
    var q = String(query || "").trim();
    var maxItems = (typeof limit === "number" && limit > 0) ? limit : 40;
    var scored = [];

    for (var i = 0; i < units.length; i++) {
        var u = units[i];
        if (!u || !u.name) continue;
        if (q.length === 0) {
            var activeBonus = (u.activeState === "active") ? 10 : 0;
            scored.push({ item: u, score: 1 + activeBonus, name: u.name.toLowerCase() });
            continue;
        }
        var s = Math.max(
            fuzzyScore(q, u.name),
            Math.round(fuzzyScore(q, u.description || "") * 0.7),
            Math.round(fuzzyScore(q, u.scope || "") * 0.5)
        );
        if (s > 0) {
            scored.push({ item: u, score: s, name: u.name.toLowerCase() });
        }
    }

    scored.sort(function(a, b) {
        if (b.score !== a.score) return b.score - a.score;
        if (a.name < b.name) return -1;
        if (a.name > b.name) return 1;
        return 0;
    });

    var out = [];
    var count = Math.min(maxItems, scored.length);
    for (var j = 0; j < count; j++) {
        out.push(scored[j].item);
    }
    return out;
}

// ==================== SAFE ARITHMETIC EVALUATOR ====================
// Recursive descent parser supporting +, -, *, /, %, ^, parentheses,
// constants (pi, e), and whitelisted math functions. No eval() / Function().

var _CALC_CONSTANTS = {
    pi: Math.PI,
    e: Math.E
};

var _CALC_FUNCTIONS = {
    sqrt: { arity: 1, fn: Math.sqrt },
    abs: { arity: 1, fn: Math.abs },
    floor: { arity: 1, fn: Math.floor },
    ceil: { arity: 1, fn: Math.ceil },
    round: { arity: 1, fn: Math.round },
    sin: { arity: 1, fn: Math.sin },
    cos: { arity: 1, fn: Math.cos },
    tan: { arity: 1, fn: Math.tan },
    ln: { arity: 1, fn: Math.log },
    log: { arity: 1, fn: function(x) { return Math.log(x) / Math.LN10; } },
    min: { arity: 2, fn: Math.min },
    max: { arity: 2, fn: Math.max },
    pow: { arity: 2, fn: Math.pow }
};

function _tokenizeCalc(expr) {
    var tokens = [];
    var i = 0;
    var n = expr.length;

    while (i < n) {
        var ch = expr.charAt(i);
        if (ch === " " || ch === "\t" || ch === "\n" || ch === "\r") {
            i += 1;
            continue;
        }
        if ((ch >= "0" && ch <= "9") || ch === ".") {
            var start = i;
            var dots = 0;
            while (i < n && ((expr.charAt(i) >= "0" && expr.charAt(i) <= "9") || expr.charAt(i) === ".")) {
                if (expr.charAt(i) === ".") dots += 1;
                i += 1;
            }
            if (dots > 1) return { error: "Invalid number format" };
            if (i < n && (expr.charAt(i) === "e" || expr.charAt(i) === "E")) {
                i += 1;
                if (i < n && (expr.charAt(i) === "+" || expr.charAt(i) === "-")) i += 1;
                var expStart = i;
                while (i < n && expr.charAt(i) >= "0" && expr.charAt(i) <= "9") i += 1;
                if (i === expStart) return { error: "Invalid exponent" };
            }
            var rawNum = expr.slice(start, i);
            if (rawNum === ".") return { error: "Invalid number" };
            var val = Number(rawNum);
            if (!isFinite(val)) return { error: "Number out of range" };
            tokens.push({ type: "number", value: val });
            continue;
        }
        if ((ch >= "a" && ch <= "z") || (ch >= "A" && ch <= "Z")) {
            var idStart = i;
            while (i < n && ((expr.charAt(i) >= "a" && expr.charAt(i) <= "z")
                    || (expr.charAt(i) >= "A" && expr.charAt(i) <= "Z"))) {
                i += 1;
            }
            var ident = expr.slice(idStart, i).toLowerCase();
            if (!_CALC_CONSTANTS.hasOwnProperty(ident) && !_CALC_FUNCTIONS.hasOwnProperty(ident)) {
                return { error: "Unknown identifier: " + ident };
            }
            tokens.push({ type: "ident", value: ident });
            continue;
        }
        if (ch === "+" || ch === "-" || ch === "*" || ch === "/" || ch === "%" || ch === "^"
                || ch === "(" || ch === ")" || ch === ",") {
            tokens.push({ type: "op", value: ch });
            i += 1;
            continue;
        }
        return { error: "Unsupported character: " + ch };
    }

    return { tokens: tokens };
}

function _formatCalcResult(val) {
    if (!isFinite(val)) return "";
    if (Math.abs(val) < 1e-12) return "0";
    var normalized = Number(val.toPrecision(12));
    return String(normalized);
}

function evaluateCalc(rawExpr) {
    var expr = String(rawExpr || "").trim();
    if (expr.length === 0) {
        return { ok: false, error: "Empty expression", value: null, formatted: "" };
    }
    if (expr.length > 256) {
        return { ok: false, error: "Expression too long", value: null, formatted: "" };
    }

    var lexed = _tokenizeCalc(expr);
    if (lexed.error) {
        return { ok: false, error: lexed.error, value: null, formatted: "" };
    }

    var tokens = lexed.tokens;
    if (tokens.length === 0) {
        return { ok: false, error: "Empty expression", value: null, formatted: "" };
    }

    var pos = 0;

    function peek() {
        return pos < tokens.length ? tokens[pos] : null;
    }

    function consume() {
        var t = tokens[pos];
        pos += 1;
        return t;
    }

    function parseExpression() {
        var left = parseTerm();
        while (peek() && peek().type === "op" && (peek().value === "+" || peek().value === "-")) {
            var op = consume().value;
            var right = parseTerm();
            left = (op === "+") ? (left + right) : (left - right);
        }
        return left;
    }

    function parseTerm() {
        var left = parsePower();
        while (peek() && peek().type === "op"
                && (peek().value === "*" || peek().value === "/" || peek().value === "%")) {
            var op = consume().value;
            var right = parsePower();
            if ((op === "/" || op === "%") && right === 0) {
                throw new Error("Division by zero");
            }
            if (op === "*") left = left * right;
            else if (op === "/") left = left / right;
            else left = left % right;
        }
        return left;
    }

    function parsePower() {
        var base = parseUnary();
        if (peek() && peek().type === "op" && peek().value === "^") {
            consume();
            var exp = parsePower();
            return Math.pow(base, exp);
        }
        return base;
    }

    function parseUnary() {
        if (peek() && peek().type === "op" && (peek().value === "+" || peek().value === "-")) {
            var op = consume().value;
            var operand = parseUnary();
            return op === "-" ? -operand : operand;
        }
        return parsePrimary();
    }

    function parsePrimary() {
        var tok = peek();
        if (!tok) throw new Error("Unexpected end of expression");

        if (tok.type === "number") {
            consume();
            return tok.value;
        }

        if (tok.type === "ident") {
            consume();
            if (_CALC_CONSTANTS.hasOwnProperty(tok.value)) {
                return _CALC_CONSTANTS[tok.value];
            }
            var spec = _CALC_FUNCTIONS[tok.value];
            if (!peek() || peek().type !== "op" || peek().value !== "(") {
                throw new Error("Expected '(' after function " + tok.value);
            }
            consume(); // '('
            var args = [];
            if (peek() && !(peek().type === "op" && peek().value === ")")) {
                args.push(parseExpression());
                while (peek() && peek().type === "op" && peek().value === ",") {
                    consume();
                    args.push(parseExpression());
                }
            }
            if (!peek() || peek().type !== "op" || peek().value !== ")") {
                throw new Error("Missing ')' in call to " + tok.value);
            }
            consume(); // ')'
            if (args.length !== spec.arity) {
                throw new Error("Invalid argument count for " + tok.value);
            }
            return spec.arity === 1 ? spec.fn(args[0]) : spec.fn(args[0], args[1]);
        }

        if (tok.type === "op" && tok.value === "(") {
            consume();
            var inner = parseExpression();
            if (!peek() || peek().type !== "op" || peek().value !== ")") {
                throw new Error("Mismatched parentheses");
            }
            consume();
            return inner;
        }

        throw new Error("Unexpected token: " + tok.value);
    }

    try {
        var result = parseExpression();
        if (pos !== tokens.length) {
            return { ok: false, error: "Unexpected trailing input", value: null, formatted: "" };
        }
        if (typeof result !== "number" || !isFinite(result) || isNaN(result)) {
            return { ok: false, error: "Result is not finite", value: null, formatted: "" };
        }
        return {
            ok: true,
            error: "",
            value: result,
            formatted: _formatCalcResult(result)
        };
    } catch (e) {
        return {
            ok: false,
            error: String(e && e.message ? e.message : e),
            value: null,
            formatted: ""
        };
    }
}

function looksLikeImplicitMath(rawQuery) {
    var text = String(rawQuery || "").trim();
    if (text.length === 0) return false;
    var first = text.charAt(0);
    if (first === "/" || first === "=") return false;
    // Reject single plain or signed numbers like "42" or "-5"
    if (/^[+-]?\s*\d+(?:\.\d+)?$/.test(text)) return false;
    // Only allow digits, decimal/comma, whitespace, math operators, parens, and ASCII letters
    if (!/^[0-9a-zA-Z.,+\-*/%^()\s]+$/.test(text)) return false;
    // Must contain at least one operator or parenthesis
    if (!/[+\-*/%^()]/.test(text)) return false;

    var hasDigit = /[0-9]/.test(text);
    var hasValidIdent = false;
    var idents = text.match(/[a-zA-Z]+/g);
    if (idents) {
        for (var i = 0; i < idents.length; i++) {
            var name = idents[i].toLowerCase();
            if (!_CALC_CONSTANTS.hasOwnProperty(name) && !_CALC_FUNCTIONS.hasOwnProperty(name)) {
                return false;
            }
            hasValidIdent = true;
        }
    }
    return hasDigit || hasValidIdent;
}
