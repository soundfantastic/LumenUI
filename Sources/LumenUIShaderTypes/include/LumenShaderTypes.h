#ifndef LumenShaderTypes_h
#define LumenShaderTypes_h

#include <simd/simd.h>

// Shared between Swift and Metal. Keep float4 members first so the
// layout is identical on both sides without manual padding.
typedef struct {
    simd_float4 accentColor;
    simd_float4 trackColor;
    simd_float4 bodyColor;
    simd_float2 size;      // view size in points
    float scale;           // pixels per point
    float time;            // seconds
    float value;           // normalized 0...1
    float pressed;         // animated 0...1
    float hover;           // animated 0...1
    float enabled;         // 0 or 1
    float radius;          // control radius in points
    float ticks;           // number of tick marks, 0 = none
} LUControlUniforms;

// Labels rendered into a mask texture (texture 0). Rects (buffer 2) are
// float4(x, y, width, height) in points, top-left origin.
typedef struct {
    simd_float4 idleColor;
    simd_float4 activeColor;
    int count;
    int active;            // -1 = none
} LULabelInfo;

// XY pad state (buffer 1). Trail points (buffer 2) are
// float4(x, y, life, 0) with x, y normalized 0...1 (y up), life 1 -> 0.
typedef struct {
    simd_float2 position;  // normalized 0...1, y up
    int trailCount;
    int gridDivisions;     // 0 = no grid
} LUXYPadInfo;

#endif
