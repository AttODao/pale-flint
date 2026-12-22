.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure authentication input & status state machine shared by LockScreen (PAM)
// and GreeterView (Greetd). Zero Quickshell dependencies for offscreen unit testing.

function resolveMode(keypadMode, isTablet, enablePinPad) {
    const km = String(keypadMode || "auto").trim().toLowerCase();
    if (km === "pin-pad" || km === "pin") {
        return "pin";
    }
    if (km === "password" || km === "input") {
        return "password";
    }
    return (!!isTablet && !!enablePinPad) ? "pin" : "password";
}

function createState(opts) {
    const o = opts || {};
    return {
        input: "",
        maxPinLength: typeof o.maxPinLength === "number" ? o.maxPinLength : 6,
        autoSubmitPin: o.autoSubmitPin === true,
        mode: o.mode === "pin" ? "pin" : "password",
        busy: false,
        errorMessage: "",
        infoMessage: "",
        promptMessage: o.promptMessage || "",
        responseRequired: o.responseRequired !== undefined ? !!o.responseRequired : true,
        responseVisible: !!o.responseVisible,
        attempts: 0,
        authenticated: false
    };
}

function syncConfig(state, opts) {
    const next = _clone(state);
    if (next.busy || next.input.length > 0) {
        return next;
    }
    const o = opts || {};
    if (o.mode !== undefined) {
        next.mode = o.mode === "pin" ? "pin" : "password";
    }
    if (typeof o.maxPinLength === "number") {
        next.maxPinLength = Math.max(0, Math.round(o.maxPinLength));
    }
    if (typeof o.autoSubmitPin === "boolean") {
        next.autoSubmitPin = o.autoSubmitPin;
    }
    return next;
}

function _clone(state) {
    return {
        input: state.input || "",
        maxPinLength: typeof state.maxPinLength === "number" ? state.maxPinLength : 6,
        autoSubmitPin: state.autoSubmitPin === true,
        mode: state.mode || "password",
        busy: !!state.busy,
        errorMessage: state.errorMessage || "",
        infoMessage: state.infoMessage || "",
        promptMessage: state.promptMessage || "",
        responseRequired: !!state.responseRequired,
        responseVisible: !!state.responseVisible,
        attempts: state.attempts || 0,
        authenticated: !!state.authenticated
    };
}

function appendChar(state, ch) {
    const next = _clone(state);
    if (next.busy || !ch) return next;
    const str = String(ch);
    if (next.mode === "pin" && next.maxPinLength > 0 && next.input.length >= next.maxPinLength) {
        return next;
    }
    next.input = next.input + str;
    // Typing clears stale error feedback immediately.
    if (next.errorMessage.length > 0) {
        next.errorMessage = "";
    }
    return next;
}

function shouldAutoSubmit(state) {
    if (!state || state.busy || state.mode !== "pin" || state.autoSubmitPin !== true) return false;
    const maxLen = typeof state.maxPinLength === "number" ? state.maxPinLength : 6;
    return maxLen > 0 && String(state.input || "").length >= maxLen;
}

function backspace(state) {
    const next = _clone(state);
    if (next.busy || next.input.length === 0) return next;
    next.input = next.input.slice(0, next.input.length - 1);
    return next;
}

function clearInput(state) {
    const next = _clone(state);
    next.input = "";
    return next;
}

function setInput(state, text) {
    const next = _clone(state);
    if (next.busy) return next;
    next.input = String(text || "");
    if (next.input.length > 0 && next.errorMessage.length > 0) {
        next.errorMessage = "";
    }
    return next;
}

function setMode(state, mode) {
    const next = _clone(state);
    next.mode = (mode === "password") ? "password" : "pin";
    return next;
}

function toggleMode(state) {
    return setMode(state, state.mode === "pin" ? "password" : "pin");
}

function beginSubmit(state) {
    const next = _clone(state);
    if (next.busy) {
        return { state: next, value: "", accepted: false };
    }
    const val = next.input;
    if (next.responseRequired && val.length === 0) {
        next.errorMessage = "Enter PIN or password";
        return { state: next, value: "", accepted: false };
    }
    next.busy = true;
    next.errorMessage = "";
    next.input = "";
    return { state: next, value: val, accepted: true };
}

function onPrompt(state, message, isError, responseRequired, responseVisible) {
    const next = _clone(state);
    const msg = String(message || "").trim();
    next.responseRequired = !!responseRequired;
    next.responseVisible = !!responseVisible;
    if (isError) {
        next.errorMessage = msg;
        next.busy = false;
    } else if (responseRequired) {
        next.promptMessage = msg;
        next.busy = false;
    } else if (msg.length > 0) {
        next.infoMessage = msg;
    }
    return next;
}

function onError(state, message) {
    const next = _clone(state);
    next.busy = false;
    next.input = "";
    next.attempts = next.attempts + 1;
    next.errorMessage = String(message || "Authentication failed").trim();
    next.authenticated = false;
    return next;
}

function onSuccess(state) {
    const next = _clone(state);
    next.busy = false;
    next.input = "";
    next.errorMessage = "";
    next.infoMessage = "";
    next.authenticated = true;
    return next;
}
