# Custom shaders

Replace the look of a control with your own fragment shader.

## Overview

Every control draws a full-screen triangle with the fragment function that its style names, for example ``LumenStyle/knobFragment``. To give a control a new look, write a fragment function with the same inputs, register the library that contains it, and point the style at it. Gestures, animation, accessibility and layout stay the same.

### Inputs

A fragment function receives:

- `[[stage_in]]`: a struct with a `float4 position [[position]]` field, in pixels with the origin at the top left. The vertex function `lumen_fullscreen_vertex` comes from LumenUI's own library.
- `buffer(0)`: `LUControlUniforms`, the same for every control: colours from the style, the view size in points, `scale` (pixels per point), `time`, the normalized `value`, animated `pressed` and `hover`, `enabled`, `radius` and `ticks`.
- `buffer(1)` and up: the control's own info struct, and for some controls extra arrays and textures, such as the label mask.

The structs are defined in `Sources/LumenUIShaderTypes/include/LumenShaderTypes.h`. Look at the built-in shader for the control in `Sources/LumenUI/Shaders/` to see exactly which buffers and textures it binds. A shader can ignore inputs it doesn't need.

Return a **premultiplied** colour. The helpers in `LumenShaderCommon.h` (`lu_coverage`, `lu_over`, `lu_sdRoundBox`, …) work that way.

### Register a library

If your shaders are in a `.metal` file of your app, Xcode compiles them into the app's default library. Register it once at launch:

```swift
if let library = LumenRenderer.shared.device.makeDefaultLibrary() {
    LumenRenderer.shared.register(library: library)
}
```

You can also compile source at runtime with ``LumenRenderer/registerLibrary(source:)``. Registered libraries are searched before LumenUI's own, so a function with a built-in name replaces the built-in one.

Source compiled at runtime can't `#include` LumenUI's headers. Copy the definitions it uses into the source without changing them, because their layout must match what Swift writes:

```swift
let source = """
#include <metal_stdlib>
using namespace metal;

struct LUVertexOut { float4 position [[position]]; };

typedef struct {
    float4 accentColor; float4 trackColor; float4 bodyColor; float4 labelColor;
    float2 size; float scale; float time; float value;
    float pressed; float hover; float enabled; float radius; float ticks;
} LUControlUniforms;

fragment float4 flat_knob_fragment(LUVertexOut in [[stage_in]],
                                   constant LUControlUniforms &u [[buffer(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    float d = length(p) - u.radius * 0.8;
    float a = 1.0 - smoothstep(-0.5, 0.5, d * u.scale);
    float4 c = mix(u.bodyColor, u.accentColor, u.value);
    return float4(c.rgb * a, a) * mix(0.4, 1.0, u.enabled);
}
"""

try LumenRenderer.shared.registerLibrary(source: source)

var style = LumenStyle.default
style.knobFragment = "flat_knob_fragment"
```

Then use the style with `.lumenStyle(style)`, or set it on a platform view.

### Whole sets

Buttons and menus pick one of several shaders by name. ``LumenStyle/buttonFragmentPrefix`` and ``LumenStyle/menuFragmentPrefix`` replace the prefix for the whole set; the slider shapes use ``LumenStyle/variantSliderFragmentPrefix``. Read the built-in names in the `.metal` files to see the suffix each variant adds.

### Stability

`LUControlUniforms` and the info structs may change between 0.x releases. The test suite checks that the Swift and Metal layouts of the built-in structs agree; if you copy a struct, check it against the header when you update LumenUI.
