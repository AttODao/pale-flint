.pragma library

var DEFAULT_FAST_MS = 120;
var DEFAULT_STANDARD_MS = 200;
var DEFAULT_EMPHASIZE_MS = 280;

function resolveMotion(reduced) {
    var isReduced = !!reduced;
    return {
        reduced: isReduced,
        fastMs: isReduced ? 0 : DEFAULT_FAST_MS,
        standardMs: isReduced ? 0 : DEFAULT_STANDARD_MS,
        emphasizeMs: isReduced ? 0 : DEFAULT_EMPHASIZE_MS
    };
}
