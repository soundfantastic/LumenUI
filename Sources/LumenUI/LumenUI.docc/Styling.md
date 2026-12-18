# Styling

Change the colours of controls, or the shader that draws them.

## Overview

A ``LumenStyle`` holds a handful of colours and the name of the fragment shader for each control. Set it on any view, and every Lumen control inside takes it:

```swift
SettingsPanel()
    .lumenStyle(.ember)
```

### Colours

| Property | Used for |
|---|---|
| `accent` | The active colour: fills, glows, selection |
| `track` | Unfilled tracks and grooves |
| `body` | Control surfaces |
| `labelColor` | Text and idle icons |
| `warningColor` | Meter warning zone, warning toasts |
| `clipColor` | Clip lights, destructive actions, error toasts |
| `successColor` | Success toasts and confirmations |

### Presets

LumenUI has four presets: `.default` (dark), `.light`, `.neon` and `.ember`. To keep a preset and change only its accent, use ``LumenStyle/accent(_:)``:

```swift
.lumenStyle(.neon.accent(.pink))
```

To build a style from scratch, pass SwiftUI colours:

```swift
.lumenStyle(LumenStyle(accent: .purple, track: .white.opacity(0.1), body: .black))
```

Other properties are plain `var`s, so you can change them on a copy:

```swift
var style = LumenStyle.default
style.labelColor = SIMD4<Float>(1, 1, 1, 1)
```

Colours are stored as straight (not premultiplied) RGBA `SIMD4<Float>` values in the 0…1 range, because they go straight to the shaders.

### Automatic style

With no style set, controls use ``LumenStyle/automatic(for:)``: `.default` in dark mode and `.light` in light mode, with the app's accent colour (the AccentColor asset, or system blue).

SwiftUI's `.tint(_:)` can't be read from outside SwiftUI, so it doesn't reach Lumen controls. Set the AccentColor asset, or use `.accent(_:)`.

### Shaders

Every control draws with the fragment function named by its style field, such as `knobFragment` or `curveEditorFragment`. Point a field at your own function to replace a control's look. See <doc:CustomShaders>.
