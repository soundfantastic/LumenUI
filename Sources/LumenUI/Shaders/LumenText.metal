#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Signed distance from each texel of a glyph cell to the glyph outline
// (flattened to line segments), negative inside by the nonzero rule.
kernel void lumen_glyph_sdf(texture2d<float, access::write> atlas [[texture(0)]],
                            constant LUGlyphJob &job [[buffer(0)]],
                            const device float4 *segments [[buffer(1)]],
                            uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= job.size.x || gid.y >= job.size.y) { return; }
    float2 p = float2(gid) + 0.5;
    float best = 1e9;
    int winding = 0;
    for (uint i = 0; i < job.segmentCount; i++) {
        float4 s = segments[job.firstSegment + i];
        float2 a = s.xy;
        float2 b = s.zw;
        float2 ab = b - a;
        float t = saturate(dot(p - a, ab) / max(dot(ab, ab), 1e-8));
        best = min(best, length(p - a - ab * t));
        float side = ab.x * (p.y - a.y) - ab.y * (p.x - a.x);
        if (a.y <= p.y) {
            if (b.y > p.y && side > 0.0) { winding++; }
        } else if (b.y <= p.y && side < 0.0) {
            winding--;
        }
    }
    float d = winding != 0 ? -best : best;
    atlas.write(float4(clamp(d, -LU_GLYPH_SPREAD, LU_GLYPH_SPREAD), 0, 0, 1), job.origin + gid);
}

struct LUGlyphVertexOut {
    float4 position [[position]];
    float2 uv;
    float pixelsPerUnit;
};

vertex LUGlyphVertexOut lumen_glyph_vertex(uint vid [[vertex_id]],
                                           uint iid [[instance_id]],
                                           constant LUGlyphQuad *quads [[buffer(0)]],
                                           constant float2 &target [[buffer(1)]]) {
    LUGlyphQuad q = quads[iid];
    float2 corner = float2(float(vid & 1), float((vid >> 1) & 1));
    float2 pixel = q.rect.xy + corner * q.rect.zw;
    LUGlyphVertexOut out;
    out.position = float4(pixel.x / target.x * 2.0 - 1.0, 1.0 - pixel.y / target.y * 2.0, 0, 1);
    out.uv = mix(q.uv.xy, q.uv.zw, corner);
    out.pixelsPerUnit = q.pixelsPerUnit;
    return out;
}

// Coverage from the distance field: a one-pixel ramp across the edge.
fragment float4 lumen_glyph_coverage(LUGlyphVertexOut in [[stage_in]],
                                     texture2d<float> atlas [[texture(0)]]) {
    constexpr sampler sdfSampler(filter::linear, address::clamp_to_edge);
    float d = atlas.sample(sdfSampler, in.uv).r;
    float coverage = saturate(0.5 - d * in.pixelsPerUnit);
    return float4(coverage, 0, 0, coverage);
}
