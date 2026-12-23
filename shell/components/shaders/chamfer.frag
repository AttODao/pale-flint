// SPDX-License-Identifier: GPL-3.0-or-later
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 uSize;        // x: width, y: height, z: effectiveChamfer, w: borderWidth
    vec4 uCorners;     // x: chamferTL, y: chamferTR, z: chamferBL, w: chamferBR (0.0 or 1.0)
    vec4 uFlags;       // x: insetHairline (0/1), y: innerInset, z: openBottom (0/1), w: cornerNotchSize
    vec4 uTopGap;      // x: topGapStart, y: topGapEnd, z: hasTopGap (0/1), w: dpr
    vec4 uFillColor;
    vec4 uBorderColor;
    vec4 uInsetColor;
    vec4 uSparkColor;
};

const float INV_SQRT2 = 0.70710678118;
const float FAR_NEG = -1e6;

vec4 overPremul(vec4 dst, vec4 src) {
    return src + dst * (1.0 - src.a);
}

void main() {
    float w = uSize.x;
    float h = uSize.y;
    if (w <= 0.0 || h <= 0.0) {
        fragColor = vec4(0.0);
        return;
    }

    vec2 p = qt_TexCoord0 * vec2(w, h);
    float c = uSize.z;
    float bw = max(0.0, uSize.w);
    float aa = max(0.5 / max(uTopGap.w, 1.0), 0.25);

    float cTL = uCorners.x > 0.5 ? c : 0.0;
    float cTR = uCorners.y > 0.5 ? c : 0.0;
    float cBL = uCorners.z > 0.5 ? c : 0.0;
    float cBR = uCorners.w > 0.5 ? c : 0.0;

    float dL = -p.x;
    float dR = p.x - w;
    float dT = -p.y;
    float dB = p.y - h;

    float dTL = cTL > 0.0 ? (cTL - p.x - p.y) * INV_SQRT2 : FAR_NEG;
    float dTR = cTR > 0.0 ? (p.x - (w - cTR) - p.y) * INV_SQRT2 : FAR_NEG;
    float dBL = cBL > 0.0 ? (-p.x + p.y - (h - cBL)) * INV_SQRT2 : FAR_NEG;
    float dBR = cBR > 0.0 ? (p.x + p.y - (w + h - cBR)) * INV_SQRT2 : FAR_NEG;

    float sd = max(max(max(dL, dR), max(dT, dB)), max(max(dTL, dTR), max(dBL, dBR)));

    // 1. Base plate fill (always closed chamfered polygon).
    float fillCov = 1.0 - smoothstep(-aa, aa, sd);
    vec4 outColor = vec4(uFillColor.rgb * uFillColor.a, uFillColor.a) * fillCov;

    // Stroke SDF: omit bottom edge and bottom chamfers when openBottom is set.
    bool openBot = uFlags.z > 0.5;
    float sdStroke = openBot
        ? max(max(max(dL, dR), dT), max(dTL, dTR))
        : sd;

    // Top gap horizontal mask (only suppresses top-edge stroke inside [topGapStart, topGapEnd]).
    float topGapMask = 0.0;
    if (uTopGap.z > 0.5) {
        topGapMask = smoothstep(uTopGap.x - aa, uTopGap.x + aa, p.x)
                   * (1.0 - smoothstep(uTopGap.y - aa, uTopGap.y + aa, p.x));
    }

    // 2. Outer border stroke (sdStroke in [-bw, 0], clipped to plate interior).
    if (bw > 0.0 && uBorderColor.a > 0.0) {
        float outerEdge = 1.0 - smoothstep(-aa, aa, sdStroke);
        float innerEdge = smoothstep(-bw - aa, -bw + aa, sdStroke);
        float borderCov = outerEdge * innerEdge * fillCov;
        if (uTopGap.z > 0.5) {
            float isTopEdge = (dT >= max(max(dL, dR), max(dTL, dTR)) - 0.001) ? 1.0 : 0.0;
            borderCov *= (1.0 - topGapMask * isTopEdge);
        }
        vec4 bSrc = vec4(uBorderColor.rgb * uBorderColor.a, uBorderColor.a) * borderCov;
        outColor = overPremul(outColor, bSrc);
    }

    // 3. 1px inner bevel inset hairline centered at sdStroke == -innerInset.
    if (uFlags.x > 0.5 && uInsetColor.a > 0.0) {
        float inset = uFlags.y;
        float distFromInset = abs(sdStroke + inset);
        float insetCov = (1.0 - smoothstep(0.5 - aa, 0.5 + aa, distFromInset)) * fillCov;
        if (uTopGap.z > 0.5) {
            float isTopEdge = (dT >= max(max(dL, dR), max(dTL, dTR)) - 0.001) ? 1.0 : 0.0;
            insetCov *= (1.0 - topGapMask * isTopEdge);
        }
        vec4 iSrc = vec4(uInsetColor.rgb * uInsetColor.a, uInsetColor.a) * insetCov;
        outColor = overPremul(outColor, iSrc);
    }

    // 4. Top-right corner notch triangle inlay: (w-n, 0), (w, 0), (w, n).
    float notch = uFlags.w;
    if (notch > 0.0 && cTR > 0.0 && uSparkColor.a > 0.0) {
        float dNotchDiag = ((w - notch) - p.x + p.y) * INV_SQRT2;
        float sdNotch = max(max(dT, dR), dNotchDiag);
        float notchCov = 1.0 - smoothstep(-aa, aa, sdNotch);
        vec4 nSrc = vec4(uSparkColor.rgb * uSparkColor.a, uSparkColor.a) * notchCov;
        outColor = overPremul(outColor, nSrc);
    }

    fragColor = outColor * qt_Opacity;
}
