# Sliders and knobs

Controls that set a number, from a rotary knob to a liquid-filled tube.

## Overview

All of these bind to a `Double` (``LumenSteppedSlider`` binds to an `Int` index), take a range, and report the start and end of a drag through `onEditingChanged`.

### Knob and slider

``LumenKnob`` is a rotary knob. Give it `steps` to make it snap, and `labels` to draw values around it:

```swift
LumenKnob("Gain", value: $gain, defaultValue: 0.5)
    .frame(width: 96, height: 96)

LumenKnob("Mode", value: $mode, in: 0...3, steps: 4,
          labels: .custom(["Off", "Low", "Mid", "High"]))
    .frame(width: 120, height: 120)
```

``LumenSlider`` is horizontal by default; set `axis: .vertical` for a fader:

```swift
LumenSlider("Volume", value: $volume, defaultValue: 0.8)
    .frame(width: 240, height: 32)

LumenSlider("Fader", value: $fader, axis: .vertical)
    .frame(width: 40, height: 200)
```

``LumenRangeSlider`` has two thumbs; drag between them to move the whole range:

```swift
LumenRangeSlider("Price", lower: $low, upper: $high, in: 0...500,
                 format: { "$\(Int($0))" })
    .frame(width: 280, height: 56)
```

### Slider shapes

Nine sliders with their own look and feel. They share one shader file, `LumenVariantSliders.metal`.

```swift
LumenLiquidSlider("Level", value: $level)
LumenStringSlider("Tension", value: $tension)
LumenRulerSlider("Rotation", value: $angle, in: -45...45, step: 0.5)
LumenSteppedSlider("Quality", selection: $quality, stops: ["Off", "Low", "Mid", "High", "Max"])
LumenScrubber("Position", value: $position, in: 0...214, waveform: levels)
LumenGradientSlider("Hue", value: $hue)
LumenArcSlider("Speed", value: $speed, in: 0...200, unit: "km/h")
LumenBipolarSlider("Pan", value: $pan)
LumenBarsSlider("Volume", value: $volume, bars: 14)
```

- ``LumenRulerSlider`` keeps moving after a fling and settles on a multiple of `step`.
- ``LumenScrubber`` draws `waveform`, a list of levels from 0 to 1, under the thumb.
- ``LumenGradientSlider`` uses a hue spectrum unless you pass `colors`.
- ``LumenBipolarSlider`` fills from the centre and catches briefly at zero.

### XY pad and wheel

``LumenXYPad`` binds two values. With `springsBack`, it returns to the centre when let go, like a joystick:

```swift
LumenXYPad("Filter", x: $cutoff, y: $resonance)
    .frame(width: 200, height: 200)

LumenXYPad("Joystick", x: $jx, y: $jy, in: -1...1, -1...1, springsBack: true)
    .frame(width: 160, height: 160)
```

``LumenWheel`` is a keyboard wheel. `.pitchBend` uses -1…1 and springs back to 0; `.modulation` uses 0…1 and stays where it is left:

```swift
LumenWheel("Pitch", value: $bend, mode: .pitchBend)
    .frame(width: 48, height: 160)
```

### Stepper

``LumenStepper`` changes a value by `step`. Holding a button repeats, faster and faster:

```swift
LumenStepper("Tempo", value: $bpm, in: 40...240, step: 0.5,
             format: { String(format: "%.1f BPM", $0) })
    .frame(width: 200, height: 44)
```
