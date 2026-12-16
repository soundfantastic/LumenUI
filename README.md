# LumenUI

Metal-rendered UI controls for iOS 17+ and macOS 14+, usable from SwiftUI, UIKit and AppKit.

Each control is drawn as signed distance fields in a fragment shader, so it stays sharp at any size and gets glows, bevels and animated states almost for free.

## Usage

### SwiftUI

```swift
import LumenUI

@State private var gain = 0.5

LumenKnob("Gain", value: $gain, defaultValue: 0.5)
    .frame(width: 96, height: 96)
    .lumenStyle(.neon)
```

### UIKit / AppKit

```swift
let knob = LumenKnobView(frame: CGRect(x: 0, y: 0, width: 96, height: 96))
knob.range = 0...1
knob.value = 0.5
knob.style = .ember
knob.onValueChange = { value in print(value) }
```

Interaction: drag vertically to change the value, double-tap or double-click to reset to `defaultValue`. On macOS, Shift gives fine control and the scroll wheel works.

## Architecture

```
Sources/
├── LumenUIShaderTypes/        C target: LUControlUniforms, shared by Swift and Metal
└── LumenUI/
    ├── Core/
    │   ├── LumenRenderer       device, queue, shader libraries, pipeline cache
    │   ├── LumenFrameScheduler one display link, on-demand rendering, one command buffer per frame
    │   ├── LumenMetalView      CAMetalLayer-backed UIView / NSView base
    │   └── LumenControlView    style, enabled, animated pressed / hover
    ├── Controls/LumenKnobView  gestures, hit testing, accessibility
    ├── SwiftUI/                LumenKnob + representable, demo preview
    ├── Style/LumenStyle        colors + shader names, .lumenStyle(_:) modifier
    └── Shaders/LumenKnob.metal fullscreen vertex, SDF helpers, knob fragment
```

- Rendering happens only when state changes or an animation is running; the display link pauses otherwise.
- Accessibility is handled in the platform view (adjustable on iOS, slider on macOS), so it works for UIKit and AppKit users too.
- Custom styles: write a fragment function taking `constant LUControlUniforms &u [[buffer(0)]]`, register it with `LumenRenderer.shared.register(library:)` or `registerLibrary(source:)`, and set `style.knobFragment` to its name.

## Building

Open `Package.swift` in Xcode, which compiles the `.metal` files into the package's default library. `swift build` on the command line does not compile Metal shaders.

The `LumenDemoView` preview in `SwiftUI/LumenDemoView.swift` shows three styled knobs.
