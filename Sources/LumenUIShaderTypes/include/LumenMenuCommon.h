#ifndef LumenMenuCommon_h
#define LumenMenuCommon_h

// Metal helpers shared by the popup menu shaders.
#ifdef __METAL_VERSION__

#include "LumenShaderCommon.h"

// Rotates p by -a (into a frame rotated by a).
static inline float2 lu_rotate(float2 p, float a) {
    float c = cos(a);
    float s = sin(a);
    return float2(c * p.x + s * p.y, -s * p.x + c * p.y);
}

// Cell `cell` of a text atlas whose cells are stacked top to bottom.
// `local` is relative to the cell's left edge, vertical center, y up, points.
static inline float lu_textCell(texture2d<float> atlas, float2 local, int cell, float2 size, float cells) {
    constexpr sampler atlasSampler(filter::linear, address::clamp_to_zero);
    float u = local.x / max(size.x, 1e-3);
    float v = 0.5 - local.y / max(size.y, 1e-3);
    float inBox = step(0.0, u) * step(u, 1.0) * step(0.0, v) * step(v, 1.0);
    float2 uv = float2(u, (float(cell) + clamp(v, 0.002, 0.998)) / max(cells, 1.0));
    return atlas.sample(atlasSampler, uv, level(0)).r * inBox;
}

// Cell `cell` of an icon atlas whose cells sit side by side; `local` is
// relative to the icon center.
static inline float lu_iconCell(texture2d<float> atlas, float2 local, float size, int cell, float cells) {
    constexpr sampler atlasSampler(filter::linear, address::clamp_to_zero);
    float2 q = local / max(size, 1e-3) + 0.5;
    float inBox = step(0.0, q.x) * step(q.x, 1.0) * step(0.0, q.y) * step(q.y, 1.0);
    float2 uv = float2((float(cell) + clamp(q.x, 0.01, 0.99)) / max(cells, 1.0), 1.0 - q.y);
    return atlas.sample(atlasSampler, uv, level(0)).r * inBox;
}

// A checkmark that draws itself as progress goes from 0 to 1.
static inline float lu_checkMark(float2 q, float size, float progress, float aa) {
    float2 a = float2(-0.45, 0.02) * size;
    float2 b = float2(-0.12, -0.32) * size;
    float2 c = float2(0.48, 0.38) * size;
    float la = length(b - a);
    float lb = length(c - b);
    float drawn = progress * (la + lb);
    float t1 = saturate(drawn / la);
    float t2 = saturate((drawn - la) / lb);
    float stroke = max(size * 0.09, 0.75);
    float d = lu_sdSegment(q, a, mix(a, b, t1), stroke);
    if (t2 > 0.0) {
        d = min(d, lu_sdSegment(q, b, mix(b, c, t2), stroke));
    }
    return progress > 0.001 ? lu_coverageAA(d, aa) : 0.0;
}

// Icon, title and checkmark of one row. `q` is relative to the row center,
// y up, in points. Returns (glyph coverage, checkmark coverage).
static inline float2 lu_menuRow(float2 q, float width, int slot,
                                constant LUMenuInfo &m,
                                texture2d<float> text, texture2d<float> icons, float aa) {
    int flags = m.itemFlags[slot];
    int cell = flags >> 8;
    float left = -width * 0.5 + 14.0;
    float glyph = 0.0;
    if ((flags & 4) != 0) {
        glyph = lu_iconCell(icons, q - float2(left + m.iconSize * 0.5, 0.0), m.iconSize, cell, m.iconCells);
    }
    float textX = left + (m.hasIcons > 0.5 ? m.iconSize + 9.0 : 0.0) - 2.0;
    glyph = max(glyph, lu_textCell(text, q - float2(textX, 0.0), cell, m.cell, m.textCells));
    float check = 0.0;
    if (slot == m.checkedSlot) {
        check = lu_checkMark(q - float2(width * 0.5 - 17.0, 0.0), 11.0, m.checkProgress, aa);
    }
    return float2(glyph, check);
}

// Text color of a row: destructive red, dimmed when disabled.
static inline float4 lu_menuTextColor(int slot, constant LUMenuInfo &m) {
    int flags = m.itemFlags[slot];
    float4 c = (flags & 1) != 0 ? m.destructiveColor : m.textColor;
    c.a *= (flags & 2) != 0 ? 0.35 : 1.0;
    return c;
}

// Soft shadow under a panel whose distance is d (shifted down a little).
static inline float lu_panelShadow(float d, float room, float strength) {
    float outside = max(d, 0.0);
    return exp(-outside / max(room * 0.35, 1.0)) * lu_glowFalloff(outside, room) * strength;
}

#endif
#endif
