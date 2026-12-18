# UIKit and AppKit

Use the platform views directly, without SwiftUI.

## Overview

Every SwiftUI control wraps a platform view: ``LumenKnob`` wraps ``LumenKnobView``, ``LumenSlider`` wraps ``LumenSliderView``, and so on. They subclass ``LumenControlView``, which is a `UIView` on iOS and iPadOS and an `NSView` on macOS, so you add them like any other view.

```swift
let knob = LumenKnobView(frame: CGRect(x: 0, y: 0, width: 96, height: 96))
knob.label = "Gain"
knob.range = 0...1
knob.value = 0.5
knob.defaultValue = 0.5
knob.style = .ember
knob.onValueChange = { value in print(value) }
knob.onEditingChanged = { editing in print(editing ? "began" : "ended") }
view.addSubview(knob)
```

### Common properties

Every ``LumenControlView`` has:

- `style`: a ``LumenStyle``. Platform views don't read the SwiftUI environment, so set it yourself; the default is ``LumenStyle/default``.
- `isEnabled`: dims the control and ignores input.
- `reduceMotion`: turns off decorative motion. Read `UIAccessibility.isReduceMotionEnabled` or `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` and pass it on.

Value controls expose the value and its range as properties, and report changes through closures such as `onValueChange`, `onChange` or `onSelectionChange`.

### Layout

Platform views work with frames and Auto Layout. Some report an intrinsic content size (the stepper, text field and instruments, for example); give the others a size with constraints or a frame. A view renders again when its bounds or the screen's scale change.

### Tooltips and toasts

``LumenTooltip`` and ``LumenToastCenter`` show the same overlays as the SwiftUI modifiers:

```swift
LumenTooltip.show("Input drive", from: knob)
LumenTooltip.hide(from: knob)

LumenToastCenter.show(LumenToast("Preset saved", kind: .success), from: view)
```

### Writing your own control

``LumenMetalView`` and ``LumenControlView`` are `open`. A subclass overrides:

- `fragmentFunctionName`: the fragment function to draw with.
- `encodeUniforms(_:time:)`: call `super` to bind `LUControlUniforms` at `buffer(0)`, then bind your own data.
- `advanceAnimations(time:)`: step animations and return `true` while another frame is needed. Call `super` so that pressed and hover keep animating.

Call `setNeedsRender()` when state changes. See <doc:CustomShaders> for what the fragment function receives.
