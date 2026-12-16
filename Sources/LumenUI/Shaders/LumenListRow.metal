#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenMenuCommon.h"
using namespace metal;

// Rounded box with one radius per corner: (top right, bottom right, top left, bottom left), y up.
static float lu_sdRoundBox4(float2 p, float2 b, float4 r) {
    r.xy = (p.x > 0.0) ? r.xy : r.zw;
    r.x = (p.y > 0.0) ? r.x : r.y;
    float2 q = abs(p) - b + r.x;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r.x;
}

// List row: surface (rounded for grouped positions), swipe actions behind
// the content, a ripple of light from the press point, selection bar,
// icon tile, texts and the accessory.
fragment float4 lumen_list_row_fragment(LUVertexOut in [[stage_in]],
                                        constant LUControlUniforms &u [[buffer(0)]],
                                        constant LUListRowInfo &r [[buffer(1)]],
                                        texture2d<float> text [[texture(0)]],
                                        texture2d<float> icons [[texture(1)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;
    float dim = mix(0.45, 1.0, u.enabled);
    float2 halfSize = u.size * 0.5;
    int position = int(r.position + 0.5);

    // Grouped rows round their outer corners.
    float k = max(r.unit, 0.2);
    float radius = 12.0 * k;
    float top = (position == 1 || position == 2) ? radius : 0.0;
    float bottom = (position == 1 || position == 4) ? radius : 0.0;
    float d = lu_sdRoundBox4(p, halfSize, float4(top, bottom, top, bottom));
    float inside = lu_coverageAA(d, aa);
    float4 col = float4(0.0);

    // Swipe actions, revealed from the trailing edge
    float revealed = max(-r.swipe, 0.0);
    int count = int(r.actionCount + 0.5);
    if (revealed > 0.5 && count > 0) {
        // Action 0 is the outermost and grows over the others on a full swipe.
        float right = halfSize.x;
        float step = revealed / float(count);
        float others = step * (1.0 - r.fullSwipe);
        float first = revealed - float(count - 1) * others;
        for (int i = 0; i < count; i++) {
            float slotRight = (i == 0) ? right : right - first - float(i - 1) * others;
            float slotLeft = (i == 0) ? right - first : slotRight - others;
            if (p.x < slotLeft || p.x > slotRight || slotRight - slotLeft < 0.5) {
                continue;
            }
            col = lu_over(col, r.actionColors[i].rgb, inside);
            float width = slotRight - slotLeft;
            float center = (slotLeft + slotRight) * 0.5;
            if (i == 0) {
                center = mix(center, slotLeft + min(r.actionWidth, width) * 0.5, r.fullSwipe);
            }
            float iconSize = 20.0 * k * saturate(width / (40.0 * k));
            if (iconSize > 1.0) {
                float m = lu_iconCell(icons, p - float2(center, 0.0), iconSize, 1 + i, r.iconCells);
                col = lu_over(col, float3(1.0), m * inside);
            }
        }
    }

    // Content, slid by the swipe
    float2 q = p - float2(r.swipe, 0.0);
    float contentD = lu_sdRoundBox4(q, halfSize, float4(top, bottom, top, bottom));
    float content = lu_coverageAA(contentD, aa) * inside;

    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));
    float3 body = bodyLuma > 0.5 ? min(u.bodyColor.rgb * 1.08 + 0.05, 1.0) : u.bodyColor.rgb * 0.95;
    body = mix(body, u.accentColor.rgb, 0.05 * u.hover + 0.1 * r.selected);
    body *= 1.0 - 0.06 * u.pressed;
    col = lu_over(col, body * mix(0.85, 1.0, dim), content * u.bodyColor.a);

    // Ripple of light from the press point
    if (r.rippleAge >= 0.0) {
        float reach = length(halfSize) * 2.2;
        float radiusNow = reach * (1.0 - exp(-r.rippleAge * 5.0));
        float fade = exp(-r.rippleAge * 3.0);
        float dist = length(q - r.ripple);
        float disc = 1.0 - smoothstep(radiusNow - 18.0 * k, radiusNow, dist);
        float z = (dist - radiusNow) / (10.0 * k);
        float ring = exp(-z * z);
        col = lu_over(col, u.accentColor.rgb, (disc * 0.12 + ring * 0.18) * fade * content * dim);
    }

    // Selection bar on the leading edge
    if (r.selected > 0.001) {
        float barHalf = halfSize.y * 0.55 * r.selected;
        float dBar = lu_sdSegment(q, float2(-halfSize.x + 3.0 * k, -barHalf), float2(-halfSize.x + 3.0 * k, barHalf), 1.5 * k);
        col = lu_over(col, u.accentColor.rgb, lu_coverageAA(dBar, aa) * content * dim);
    }

    // Icon tile
    if (r.iconTile.z > 0.5) {
        float2 tq = q - r.iconTile.xy;
        float tile = lu_coverageAA(lu_sdRoundBox(tq, float2(r.iconTile.z * 0.5), r.iconTile.w), aa);
        float3 tileRGB = r.iconColor.rgb * (1.0 + 0.12 * saturate(tq.y / r.iconTile.z + 0.5));
        col = lu_over(col, min(tileRGB, 1.0), tile * content * dim);
        float m = lu_iconCell(icons, tq, r.iconTile.z * 0.72, 0, r.iconCells);
        col = lu_over(col, float3(1.0), m * tile * content * dim);
    }

    // Texts: title, subtitle, value, badge number
    for (int i = 0; i < LU_ROW_TEXTS; i++) {
        float4 t = r.texts[i];
        if (t.z < -0.5 || t.w < 0.001) {
            continue;
        }
        float3 rgb = u.labelColor.rgb;
        float alpha = t.w;
        if (i == 3) {
            // Badge: accent capsule behind the number
            float2 bc = float2(r.accessoryX, t.y);
            float dBadge = lu_sdRoundBox(q - bc, float2(r.badgeWidth * 0.5, 10.0 * k), 10.0 * k);
            col = lu_over(col, u.accentColor.rgb, lu_coverageAA(dBadge, aa) * content * dim);
            float accentLuma = dot(u.accentColor.rgb, float3(0.2126, 0.7152, 0.0722));
            rgb = accentLuma > 0.55 ? float3(0.08, 0.07, 0.05) : float3(1.0);
        }
        float s = max(r.textScale[i], 0.1);
        float m = lu_textCell(text, (q - t.xy) / s, int(t.z), r.cell, r.textCells);
        col = lu_over(col, rgb, m * alpha * content * dim * u.labelColor.a);
    }

    // Accessory
    int accessory = int(r.accessory + 0.5);
    float2 aq = q - float2(r.accessoryX, 0.0);
    if (accessory == 1 || accessory == 3) {
        float2 cq = (q - float2(halfSize.x - 18.0 * k, 0.0)) / k;
        float dChevron = min(lu_sdSegment(cq, float2(-2.5, 5.0), float2(2.5, 0.0), 0.9),
                             lu_sdSegment(cq, float2(2.5, 0.0), float2(-2.5, -5.0), 0.9)) * k;
        col = lu_over(col, u.labelColor.rgb, lu_coverageAA(dChevron, aa) * 0.4 * content * dim);
    } else if (accessory == 2) {
        float check = lu_checkMark(aq, 13.0 * k, 1.0, aa);
        col = lu_over(col, u.accentColor.rgb, check * content * dim);
    } else if (accessory == 5) {
        float2 trackHalf = float2(17.0, 10.5) * k;
        float dTrack = lu_sdRoundBox(aq, trackHalf, trackHalf.y);
        float3 trackRGB = mix(u.trackColor.rgb * 0.5 + body * 0.5, u.accentColor.rgb, r.toggleOn);
        float trackA = mix(min(u.trackColor.a * 3.0, 1.0), 1.0, r.toggleOn);
        col = lu_over(col, trackRGB, lu_coverageAA(dTrack, aa) * trackA * content * dim);
        float knobX = mix(-trackHalf.x + trackHalf.y, trackHalf.x - trackHalf.y, r.toggleOn);
        float dKnob = length(aq - float2(knobX, 0.0)) - (trackHalf.y - 2.0);
        col = lu_over(col, float3(0.0), (1.0 - smoothstep(-k, 3.0 * k, dKnob + 0.5 * k)) * 0.25 * content);
        col = lu_over(col, float3(0.97), lu_coverageAA(dKnob, aa) * content * dim);
    }

    // Separator
    if ((position == 0 || position == 2 || position == 3) && r.separatorInset >= 0.0) {
        float x0 = -halfSize.x + r.separatorInset;
        float dSep = abs(q.y + halfSize.y - 0.25) - 0.25;
        float sep = lu_coverageAA(dSep, aa) * step(x0, q.x);
        col = lu_over(col, u.trackColor.rgb, sep * min(u.trackColor.a * 1.4, 1.0) * content);
    }

    return col;
}
