# Curve editors

Edit timing curves, splines, tone curves, automation and transfer functions.

## Overview

The eight curve editors share one shader, `LumenCurveEditor.metal`, that draws lines, fills, handles and marks from a list of primitives. Each editor binds a model value; the maths that the editors draw is public, so your code can evaluate the same curve.

### Easing

``LumenEasingEditor`` edits a cubic Bézier timing curve, a ``LumenEasing``, with a preview that animates along it:

```swift
@State private var easing = LumenEasing.easeInOut

LumenEasingEditor(easing: $easing)
    .frame(width: 280, height: 320)

let y = easing.value(at: 0.5)
```

Presets: `.linear`, `.ease`, `.easeIn`, `.easeOut`, `.easeInOut`, `.overshoot`.

### Spline

``LumenSplineEditor`` binds an array of points in the unit square (y up), drawn as a smooth curve. Tap to add a point, double-tap one to remove it:

```swift
@State private var shape = [CGPoint(x: 0, y: 0.2), CGPoint(x: 0.5, y: 0.9), CGPoint(x: 1, y: 0.4)]

LumenSplineEditor(points: $shape)
    .frame(width: 280, height: 200)
```

### Tone curve

``LumenToneCurveEditor`` edits ``LumenToneCurves``: an RGB curve and one curve per channel, over an optional histogram (values 0 to 1). ``LumenToneCurves/value(_:channel:)`` evaluates a curve:

```swift
@State private var curves = LumenToneCurves()
@State private var channel = LumenToneCurves.Channel.rgb

LumenToneCurveEditor(curves: $curves, channel: $channel, histogram: histogram)
    .frame(width: 280, height: 280)
```

### Automation lane

``LumenAutomationLane`` edits ``LumenAutomationPoint`` breakpoints. Drag a segment up or down to bend it. ``LumenCurveMath/automationValue(_:at:)`` gives the value at a time:

```swift
@State private var lane = [
    LumenAutomationPoint(time: 0, value: 0.2),
    LumenAutomationPoint(time: 0.5, value: 0.8, bend: 0.4),
    LumenAutomationPoint(time: 1, value: 0.3),
]

LumenAutomationLane(points: $lane, playhead: position)
    .frame(height: 140)
```

### Waveshaper, velocity and spring

These bind one or two numbers and draw the curve they define. ``LumenCurveMath`` has the matching functions: `waveshape(_:drive:)`, `velocity(_:bend:)` and `springResponse(_:stiffness:damping:)`.

```swift
LumenWaveshaper(drive: $drive)
    .frame(width: 240, height: 240)

LumenVelocityCurve(bend: $bend, hit: lastHit)
    .frame(width: 240, height: 240)

LumenSpringEditor(stiffness: $stiffness, damping: $damping)
    .frame(width: 280, height: 240)
```

``LumenVelocityCurve`` marks an incoming note when you pass a ``LumenVelocityHit``; give each hit a new `id`.

### Pen path

``LumenPenPath`` is a small pen tool. Anchors are in the unit square (y up). Click or tap to add an anchor, drag to pull out curve handles, and click the first anchor to close the path:

```swift
@State private var anchors: [LumenPenAnchor] = []
@State private var closed = false

LumenPenPath(anchors: $anchors, isClosed: $closed)
    .frame(width: 320, height: 240)
```
