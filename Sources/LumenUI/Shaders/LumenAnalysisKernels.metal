#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Vectorscope, step 1: every sample splats into the four nearest cells of a
// fixed-point accumulation grid (atomics: many samples land on one cell).
kernel void lumen_phosphor_splat(const device float2 *samples [[buffer(0)]],
                                 device atomic_uint *accumulator [[buffer(1)]],
                                 constant LUPhosphorInfo &info [[buffer(2)]],
                                 uint id [[thread_position_in_grid]]) {
    if (id >= info.count) { return; }
    float2 lr = samples[id] * info.gain;
    float2 p = float2((lr.y - lr.x) * 0.7071, (lr.x + lr.y) * 0.7071);
    float n = float(info.resolution);
    float mid = n * 0.5;
    float x = mid + p.x * (mid - 1.0) - 0.5;
    float y = mid - p.y * (mid - 1.0) - 0.5;
    int x0 = int(floor(x));
    int y0 = int(floor(y));
    if (x0 < 0 || y0 < 0 || x0 >= int(n) - 1 || y0 >= int(n) - 1) { return; }
    float fx = x - float(x0);
    float fy = y - float(y0);
    float w = info.weight * 65536.0;
    uint base = uint(y0) * info.resolution + uint(x0);
    atomic_fetch_add_explicit(&accumulator[base], uint(w * (1.0 - fx) * (1.0 - fy)), memory_order_relaxed);
    atomic_fetch_add_explicit(&accumulator[base + 1], uint(w * fx * (1.0 - fy)), memory_order_relaxed);
    atomic_fetch_add_explicit(&accumulator[base + info.resolution], uint(w * (1.0 - fx) * fy), memory_order_relaxed);
    atomic_fetch_add_explicit(&accumulator[base + info.resolution + 1], uint(w * fx * fy), memory_order_relaxed);
}

// Step 2: fade the persistent intensity, add this frame's hits, clear the
// accumulator and write the tone-mapped image the fragment shader shows.
kernel void lumen_phosphor_resolve(device float *intensity [[buffer(0)]],
                                   device atomic_uint *accumulator [[buffer(1)]],
                                   constant LUPhosphorInfo &info [[buffer(2)]],
                                   texture2d<float, access::write> image [[texture(0)]],
                                   uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= info.resolution || gid.y >= info.resolution) { return; }
    uint i = gid.y * info.resolution + gid.x;
    uint hits = atomic_exchange_explicit(&accumulator[i], 0u, memory_order_relaxed);
    float v = intensity[i] * info.decay + float(hits) / 65536.0;
    v = v < 0.002 ? 0.0 : v;
    intensity[i] = v;
    image.write(float4(1.0 - exp(-v * 1.5), 0, 0, 1), gid);
}

// Waveform: min, max and RMS of the samples under each pixel column.
// Columns of a few samples also take the next one, so zoomed-in waveforms
// stay joined from column to column.
kernel void lumen_waveform_columns(const device float *samples [[buffer(0)]],
                                   device float4 *columns [[buffer(1)]],
                                   constant LUWaveformColumnsInfo &info [[buffer(2)]],
                                   uint c [[thread_position_in_grid]]) {
    if (c >= info.columns) { return; }
    float a = info.startFraction + float(c) * info.span;
    int lo = int(info.start) + int(floor(a));
    int hi = max(int(info.start) + int(ceil(a + info.span)), lo + 1);
    int count = int(info.sampleCount);
    if (lo >= count || count == 0) {
        columns[c] = float4(0);
        return;
    }
    if (hi - lo <= 8) { hi += 1; }
    lo = max(lo, 0);
    hi = min(hi, count);
    float mn = 1e9, mx = -1e9, sq = 0.0;
    for (int i = lo; i < hi; i++) {
        float v = samples[i];
        mn = min(mn, v);
        mx = max(mx, v);
        sq += v * v;
    }
    columns[c] = float4(mn, mx, sqrt(sq / float(max(hi - lo, 1))), 0);
}
