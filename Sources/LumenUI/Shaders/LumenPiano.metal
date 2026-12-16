#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

constant int lu_whitePosition[12] = {0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6};
constant int lu_whiteSemitone[7] = {0, 2, 4, 5, 7, 9, 11};

// Index of a note among all white keys (C-1 = 0), and back.
static int lu_whiteIndex(int note) { return (note / 12) * 7 + lu_whitePosition[note % 12]; }
static int lu_whiteNote(int white) { return (white / 7) * 12 + lu_whiteSemitone[white % 7]; }
// C, D, F, G and A have a black key to their right.
static bool lu_hasBlackAfter(int white) {
    int position = white % 7;
    return position == 0 || position == 1 || position == 3 || position == 4 || position == 5;
}

// Piano keyboard: ivory and ebony keys that dip when pressed, glow in the
// accent color by velocity, leave a fading light above the key after
// release, and show dots for scale tones (brighter for the root).
fragment float4 lumen_piano_fragment(LUVertexOut in [[stage_in]],
                                     constant LUControlUniforms &u [[buffer(0)]],
                                     constant LUPianoInfo &k [[buffer(1)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;
    float dim = mix(0.45, 1.0, u.enabled);

    float top = u.size.y * 0.5 - k.topInset;
    float bottom = -u.size.y * 0.5 + 1.0;
    float keysHeight = max(top - bottom, 1.0);
    float left = -u.size.x * 0.5 + 1.0;
    float whiteWidth = (u.size.x - 2.0) / float(max(k.whiteCount, 1));
    int baseWhite = lu_whiteIndex(k.lowestNote);
    int whiteIndex = clamp(int(floor((p.x - left) / whiteWidth)), 0, max(k.whiteCount - 1, 0));
    float3 accent = u.accentColor.rgb;

    float4 col = float4(0.0);

    // White key under the pixel
    {
        int note = lu_whiteNote(baseWhite + whiteIndex);
        int slot = note - k.lowestNote;
        float4 state = (slot >= 0 && slot < k.keyCount) ? k.keys[slot] : float4(0.0);
        float dip = state.z * 1.5;
        float2 center = float2(left + (float(whiteIndex) + 0.5) * whiteWidth, bottom + keysHeight * 0.5 - dip * 0.5);
        float d = lu_sdRoundBox(p - center, float2(whiteWidth * 0.5 - 0.7, keysHeight * 0.5 - dip * 0.5), 3.5);
        float cover = lu_coverageAA(d, aa);
        float yN = saturate((p.y - bottom) / keysHeight);
        float3 ivory = float3(0.94, 0.93, 0.90) * mix(1.0, 0.9, yN) * (1.0 - 0.1 * state.z);
        col = lu_over(col, ivory * mix(0.75, 1.0, dim), cover);
        // Velocity glow rising from the front edge
        float glow = state.x * mix(0.4, 1.0, state.y);
        col = lu_over(col, accent, glow * (1.0 - yN) * 0.85 * cover * dim);
        // Scale dot
        if (state.w > 0.5) {
            float dDot = length(p - float2(center.x, bottom + whiteWidth * 0.45)) - whiteWidth * 0.12;
            col = lu_over(col, accent, lu_coverageAA(dDot, aa) * (state.w > 1.5 ? 1.0 : 0.5) * cover * dim);
        }
    }

    // Black keys left and right of that white key
    for (int side = -1; side <= 0; side++) {
        int white = whiteIndex + side;
        if (white < 0 || white >= k.whiteCount - 1 || !lu_hasBlackAfter(baseWhite + white)) {
            continue;
        }
        int note = lu_whiteNote(baseWhite + white) + 1;
        int slot = note - k.lowestNote;
        if (slot < 0 || slot >= k.keyCount) {
            continue;
        }
        float4 state = k.keys[slot];
        float height = keysHeight * k.blackHeight;
        float dip = state.z * 1.2;
        float2 center = float2(left + float(white + 1) * whiteWidth, top - height * 0.5 - dip * 0.5);
        float2 half_ = float2(whiteWidth * 0.31, height * 0.5 - dip * 0.5);
        float d = lu_sdRoundBox(p - center, half_, 2.5);
        // Soft shadow on the white keys
        col = lu_over(col, float3(0.0), (1.0 - smoothstep(-1.0, 4.0, lu_sdRoundBox(p - center + float2(-1.5, 2.0), half_, 2.5))) * 0.35);
        float cover = lu_coverageAA(d, aa);
        float yN = saturate((p.y - (center.y - half_.y)) / max(2.0 * half_.y, 1.0));
        float3 ebony = mix(float3(0.07, 0.07, 0.08), float3(0.2, 0.2, 0.22), smoothstep(0.75, 1.0, yN));
        // Bevel at the front
        ebony = mix(ebony, float3(0.24, 0.24, 0.27), (1.0 - smoothstep(0.0, 0.1, yN)) * 0.8);
        ebony *= 1.0 - 0.25 * state.z;
        col = lu_over(col, ebony, cover);
        float glow = state.x * mix(0.4, 1.0, state.y);
        col = lu_over(col, accent, glow * (1.0 - yN) * 0.9 * cover * dim);
        if (state.w > 0.5) {
            float dDot = length(p - float2(center.x, center.y - half_.y + whiteWidth * 0.3)) - whiteWidth * 0.09;
            col = lu_over(col, accent, lu_coverageAA(dDot, aa) * (state.w > 1.5 ? 1.0 : 0.5) * cover * dim);
        }
    }

    // Light above the keys: each glowing key throws a soft light upward.
    if (p.y > top - 2.0 && k.topInset > 1.0) {
        float light = 0.0;
        for (int slot = 0; slot < k.keyCount; slot++) {
            float4 state = k.keys[slot];
            if (state.x < 0.01) {
                continue;
            }
            int note = k.lowestNote + slot;
            int pc = note % 12;
            bool black = pc == 1 || pc == 3 || pc == 6 || pc == 8 || pc == 10;
            float x = black ? left + float(lu_whiteIndex(note - 1) - baseWhite + 1) * whiteWidth
                            : left + (float(lu_whiteIndex(note) - baseWhite) + 0.5) * whiteWidth;
            float dx = (p.x - x) / (whiteWidth * 0.6);
            light += exp(-dx * dx) * state.x * mix(0.5, 1.0, state.y);
        }
        float rise = saturate((p.y - top) / k.topInset);
        col = lu_over(col, accent, saturate(light) * (1.0 - rise) * 0.8 * step(top, p.y) * dim);
    }
    return col;
}
