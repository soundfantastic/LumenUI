#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// One oversized triangle covering the whole drawable.
vertex LUVertexOut lumen_fullscreen_vertex(uint vid [[vertex_id]]) {
    float2 uv = float2((vid << 1) & 2, vid & 2);
    LUVertexOut out;
    out.position = float4(uv * 2.0 - 1.0, 0.0, 1.0);
    return out;
}
