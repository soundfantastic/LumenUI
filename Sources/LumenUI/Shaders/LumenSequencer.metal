#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Step sequencer: cells pop when toggled, show their velocity, flash when the
// playhead triggers them, and a band of light sweeps with the playhead.
fragment float4 lumen_sequencer_fragment(LUVertexOut in [[stage_in]],
                                         constant LUControlUniforms &u [[buffer(0)]],
                                         constant LUSequencerInfo &s [[buffer(1)]],
                                         texture2d<float> labels [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;
    float dim = mix(0.45, 1.0, u.enabled);
    float3 accent = u.accentColor.rgb;
    float4 col = float4(0.0);

    if (s.hasLabels > 0.5) {
        float m = lu_sampleMask(labels, p, s.labelRect);
        col = lu_over(col, u.labelColor.rgb, m * 0.6 * u.labelColor.a * dim);
    }

    float cellWidth = s.grid.z / float(max(s.steps, 1));
    float cellHeight = s.grid.w / float(max(s.rows, 1));
    float2 local = p - s.grid.xy;
    if (local.x < -2.0 || local.y < -2.0 || local.x > s.grid.z + 2.0 || local.y > s.grid.w + 2.0) {
        return col;
    }

    // Playhead light behind the cells
    if (s.playhead >= 0.0) {
        float headX = (s.playhead + 0.5) * cellWidth;
        float dx = (local.x - headX) / cellWidth;
        float band = exp(-dx * dx * 1.5) * step(0.0, local.y) * step(local.y, s.grid.w);
        col = lu_over(col, accent, band * 0.16 * dim);
    }

    int step_ = clamp(int(floor(local.x / cellWidth)), 0, s.steps - 1);
    int rowFromBottom = clamp(int(floor(local.y / cellHeight)), 0, s.rows - 1);
    int row = s.rows - 1 - rowFromBottom;
    int index = row * s.steps + step_;
    float on = s.cells[index / 4][index % 4];
    float velocity = s.velocities[index / 4][index % 4];

    float2 center = float2((float(step_) + 0.5) * cellWidth, (float(rowFromBottom) + 0.5) * cellHeight);
    float2 half_ = float2(cellWidth * 0.5 - 2.0, cellHeight * 0.5 - 3.0);
    float2 q = local - center;
    float d = lu_sdRoundBox(q, half_, 4.0);
    float cover = lu_coverageAA(d, aa);

    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));
    float beat = fmod(floor(float(step_) / max(s.stepsPerBeat, 1.0)), 2.0);
    float3 body = u.bodyColor.rgb * (bodyLuma > 0.5 ? (beat > 0.5 ? 0.94 : 1.0) : (beat > 0.5 ? 1.0 : 1.15));
    col = lu_over(col, min(body, 1.0) * mix(0.85, 1.0, dim), cover * u.bodyColor.a);

    // Triggered: a flash that fades over the step
    float flash = 0.0;
    if (s.playhead >= 0.0 && int(floor(s.playhead)) == step_ && on > 0.5) {
        flash = 1.0 - fract(s.playhead);
    }

    if (on > 0.01) {
        float pop = on * (1.0 + 0.18 * sin(on * M_PI_F));
        float dOn = lu_sdRoundBox(q, half_ * pop, 4.0 * pop);
        float onCover = lu_coverageAA(dOn, aa);
        float3 fill = mix(accent * 0.55, accent, velocity);
        fill = mix(fill, float3(1.0), flash * 0.45);
        col = lu_over(col, fill, onCover * mix(0.7, 1.0, velocity) * dim);
        // Velocity bar along the bottom
        float barWidth = (2.0 * half_.x - 8.0) * velocity * on;
        float barY = -half_.y + 4.0;
        float dBar = lu_sdSegment(q, float2(-half_.x + 4.0, barY), float2(-half_.x + 4.0 + max(barWidth, 0.01), barY), 0.9);
        col = lu_over(col, float3(1.0), lu_coverageAA(dBar, aa) * 0.45 * onCover * dim);
        if (flash > 0.0) {
            float glow = exp(-max(dOn, 0.0) / 4.0) * flash * 0.7 * step(0.0, dOn);
            col = lu_over(col, accent, glow * dim);
        }
    }

    float dRim = abs(d) - 0.5;
    col = lu_over(col, u.trackColor.rgb, lu_coverageAA(dRim, aa) * u.trackColor.a * (1.0 - on) * dim);
    return col;
}
