# LumenUI

Metal-rendered UI controls for iOS 17+ and macOS 14+, usable from SwiftUI, UIKit and AppKit.

Each control is drawn by a fragment shader using signed distance fields: shapes, glows, bevels and text all come from the GPU, so controls stay sharp at any size and animate without Core Animation layers. Two things are not drawn by the shaders themselves: SF Symbols, which the system rasterises once into an icon atlas that the shaders sample, and the editing part of `LumenTextField` (see [What is not Metal](#what-is-not-metal)).

![LumenUI controls: EQ, knob, colour wheel, vectorscope, tuner, liquid gauge, XY pad, sequencer, waveform editor, stomp switch, meter, piano, fretboard, tab bar, segmented picker, button and progress ring](Docs/hero.png)

<sub>Every control above is a real render from the test suite.</sub>

- [Examples](#examples)
- [Requirements](#requirements)
- [Installation](#installation)
- [Quick start](#quick-start)
- [Controls](#controls)
- [Styling](#styling)
- [Audio data](#audio-data)
- [UIKit and AppKit](#uikit-and-appkit)
- [Interaction and accessibility](#interaction-and-accessibility)
- [Custom shaders](#custom-shaders)
- [Architecture](#architecture)
- [Performance](#performance)
- [Tests and CI](#tests-and-ci)
- [Demo apps](#demo-apps)
- [Documentation](#documentation)
- [License](#license)

## Examples

The repository contains two apps that show how to use the controls:

| App | For | What it shows |
|---|---|---|
| [LumenDemo](Demo/LumenDemo) | SwiftUI, iOS and macOS | Every control, live, with the code that makes it |
| [LumenUIKitDemo](Demo/LumenUIKitDemo/Sources) | UIKit, iOS | Eight small screens to copy: knobs, mixer, settings list, form, scope, styles, menus, many controls |

Open `Demo/LumenDemos.xcworkspace` and choose the app in Xcode's scheme menu. To run on a device, select your own team under Signing & Capabilities.

## Requirements

| | Minimum |
|---|---|
| iOS / iPadOS | 17.0 |
| macOS | 14.0 |
| Xcode | 16.0 (Swift tools version 6.0) |
| Swift | The package builds in Swift 6 language mode; apps in Swift 5 or 6 mode can use it |
| GPU | Any Metal device. The iOS Simulator works. |

## Installation

LumenUI is distributed with Swift Package Manager.

**Xcode:** File > Add Package Dependencies…, enter the repository URL and choose "Up to Next Major Version" from `0.2.0`:

```
https://github.com/soundfantastic/LumenUI.git
```

**Package.swift:**

```swift
dependencies: [
    .package(url: "https://github.com/soundfantastic/LumenUI.git", from: "0.2.0")
],
targets: [
    .target(name: "MyApp", dependencies: [
        .product(name: "LumenUI", package: "LumenUI")
    ])
]
```

The shaders are compiled by Xcode into the package's resource bundle. `swift build` on the command line does not compile `.metal` files, so build with Xcode or `xcodebuild`.

## Quick start

```swift
import SwiftUI
import LumenUI

struct MixerStrip: View {
    @State private var gain = 0.5
    @State private var bypass = false
    @State private var tab = 0

    var body: some View {
        VStack(spacing: 20) {
            LumenKnob("Gain", value: $gain, defaultValue: 0.5)
                .frame(width: 96, height: 96)

            LumenToggle("Bypass", isOn: $bypass)
                .frame(width: 64, height: 36)

            LumenButton("Save", variant: .aurora) { save() }
                .frame(width: 160, height: 48)

            LumenTabBar(selection: $tab, items: [
                LumenTabItem("Home", systemImage: "house.fill"),
                LumenTabItem("Search", systemImage: "magnifyingglass"),
            ])
            .frame(height: 96)
        }
        .lumenStyle(.neon)
    }

    func save() {}
}
```

Controls fill the frame you give them, so always set one. Every SwiftUI view reads `\.lumenStyle`, `\.isEnabled` and Reduce Motion from the environment.

## Controls

Every SwiftUI view below also has a platform view (`LumenKnobView`, `LumenSliderView`, …) for UIKit and AppKit. Each group links to its article in the DocC documentation.

### Rotary and linear ([Sliders and knobs](Sources/LumenUI/LumenUI.docc/SlidersAndKnobs.md))

![Knobs, arc slider, XY pad, wheel, sliders, range slider, stepper and the nine slider shapes](Docs/controls-sliders.png)

| View | What it is |
|---|---|
| `LumenKnob` | Rotary knob, optional steps and value labels around it |
| `LumenSlider` | Horizontal or vertical slider, optional steps |
| `LumenRangeSlider` | Two thumbs, draggable range, value labels |
| `LumenLiquidSlider` | A bubble moving through a tube of liquid that sloshes |
| `LumenStringSlider` | A string that bends under the thumb and vibrates when let go |
| `LumenRulerSlider` | Ticks under a centre line, fling and snap to `step` |
| `LumenSteppedSlider` | Labelled stops with detents |
| `LumenScrubber` | Waveform seek bar with a magnifying lens |
| `LumenGradientSlider` | Gradient track with a colour loupe |
| `LumenArcSlider` | Glowing arc with the value inside |
| `LumenBipolarSlider` | Centre-out pan or trim that catches at zero |
| `LumenBarsSlider` | Rising bars |
| `LumenXYPad` | Two-axis pad with trail and grid, optional spring-back |
| `LumenWheel` | Pitch-bend (springs to centre) or modulation wheel |
| `LumenStepper` | −/+ with a rolling value and accelerating hold-to-repeat |

### Audio and analysis ([Audio and analysis](Sources/LumenUI/LumenUI.docc/AudioAndAnalysis.md))

![EQ, waveform editor, spectrum scope, envelope editor, level meter, strobe tuner and vectorscope](Docs/controls-audio.png)

| View | What it is |
|---|---|
| `LumenScope` | Spectrum bars, spectrum line or waveform, fed by `LumenScopeSource` |
| `LumenMeter` | Segmented level meter with peak hold and clip light, fed by `LumenMeterSource` or fixed levels |
| `LumenEnvelopeEditor` | Draggable ADSR curve with optional playhead |
| `LumenEQ` | Parametric EQ: per-pixel response from biquads, live spectrum, draggable nodes |
| `LumenTuner` | Strobe tuner, chromatic or per string |
| `LumenWaveformEditor` | Peak and RMS overview, zoom to single samples, selection, loop, playhead |
| `LumenVectorscope` | Phosphor goniometer with persistence and a phase-correlation meter, fed by `LumenStereoSource` |

### Instruments ([Instruments](Sources/LumenUI/LumenUI.docc/Instruments.md))

![Piano, fretboard, step sequencer and pad grid](Docs/controls-instruments.png)

| View | What it is |
|---|---|
| `LumenPiano` | Keys dip and glow by velocity, multi-touch, scale marks |
| `LumenSequencer` | Step grid with velocity bars, paint and velocity drags, playhead |
| `LumenFretboard` | Real fret spacing, vibrating strings, scale marks, strumming |
| `LumenPadGrid` | Up to 64 pads lit by velocity and pressure, ripples through neighbours |

### Buttons and switches ([Buttons and switches](Sources/LumenUI/LumenUI.docc/ButtonsAndSwitches.md))

![Button variants, hold, cooldown, dissolve, slide to confirm, split button, transport, action button, icon toggle, toggle and stomp button](Docs/controls-buttons.png)

| View | What it is |
|---|---|
| `LumenButton` | Variants `.ripple`, `.aurora`, `.jelly`, `.keycap`, `.magnetic`, `.neon`, `.arcade`; optional loading/done phase |
| `LumenHoldButton` | Hold to confirm |
| `LumenSlideToConfirm` | Drag the thumb to the end to confirm |
| `LumenCooldownButton` | Light traces the border while it waits, with a countdown title |
| `LumenDissolveButton` | Breaks into particles after a destructive action |
| `LumenSplitButton` | Main action plus an arrow segment that opens a Lumen menu |
| `LumenActionButton` | Floating button that fans out into actions |
| `LumenTransport` | Play/pause, stop, record, rewind, forward, joined or separate |
| `LumenIconToggle` | Heart or star with a particle burst |
| `LumenKeycap` | Latching keycap |
| `LumenToggle` | Pill toggle |
| `LumenStompButton` | Guitar-pedal footswitch, latching or momentary |

### Curves ([Curve editors](Sources/LumenUI/LumenUI.docc/CurveEditors.md))

![Easing, spline, tone curve, automation, waveshaper, velocity, spring and pen editors](Docs/controls-curves.png)

| View | What it is |
|---|---|
| `LumenEasingEditor` | Cubic-Bézier timing curve with a live preview (`LumenEasing`) |
| `LumenSplineEditor` | Free points on a smooth curve |
| `LumenToneCurveEditor` | RGB and per-channel curves over a histogram (`LumenToneCurves`) |
| `LumenAutomationLane` | Breakpoints with bendable segments and a playhead |
| `LumenWaveshaper` | Drive-shaped transfer curve with signal in and out |
| `LumenVelocityCurve` | MIDI velocity response |
| `LumenSpringEditor` | Spring response with a bouncing preview |
| `LumenPenPath` | Anchors, curve handles, open or closed paths |

The maths behind these is public in `LumenEasing`, `LumenToneCurves` and `LumenCurveMath`.

### Navigation, input and feedback ([Navigation and feedback](Sources/LumenUI/LumenUI.docc/NavigationAndFeedback.md))

![Tab bar, segmented picker, menus, list rows, text field, toast, tooltip, colour wheel, radial menu, progress ring and liquid gauge](Docs/controls-navigation.png)

| View | What it is |
|---|---|
| `LumenSegmentedPicker` | Liquid pill that stretches between segments |
| `LumenTabBar` | Gooey bubble that flows between tabs |
| `LumenRadialMenu` | Petals that pop out from a centre button |
| `LumenMenu`, `LumenPicker` | Popup menus in five looks: liquid, spotlight, fan, unfold, drum |
| `LumenListRow` | Icon tile, subtitle, accessories, swipe actions, grouped corners |
| `LumenTextField` | Floating label, focus bloom, error shake |
| `LumenColorWheel` | Hue ring plus saturation/brightness disc |
| `LumenProgressRing` | Determinate with percentage, or indeterminate |
| `LumenLiquidGauge` | Capsule or circle filled with liquid, optional device tilt (iOS) |
| `.lumenTooltip(_:)` | Tooltip after a hover or long press |
| `.lumenToast(_:)` | Toast that drops in from the top, coloured by kind |

## Styling

`LumenStyle` holds the colours and the name of the fragment shader for each control.

| Property | Used for |
|---|---|
| `accent` | Active colour: fills, glows, selection |
| `track` | Unfilled tracks and grooves |
| `body` | Control surfaces |
| `labelColor` | Text and idle icons |
| `warningColor`, `clipColor`, `successColor` | Meter zones, destructive actions, toasts |

Presets: `.default`, `.light`, `.neon`, `.ember`.

```swift
// Whole subtree
.lumenStyle(.ember)

// Keep a preset, change only the accent
.lumenStyle(.neon.accent(.pink))

// Fully custom
.lumenStyle(LumenStyle(accent: .purple, track: .white.opacity(0.1), body: .black))
```

With no style set, controls use `LumenStyle.automatic(for:)`: `.default` in dark mode, `.light` in light mode, with the app's accent colour (the AccentColor asset, or system blue). SwiftUI's `.tint(_:)` can't be read from outside SwiftUI, so set the AccentColor asset or use `.accent(_:)`.

## Audio data

Scopes, meters and the vectorscope read from thread-safe sources. Push to them from any thread, for example an audio tap; the views pick up the latest data on their next frame.

```swift
let spectrum = LumenScopeSource()
let meters = LumenMeterSource()
let stereo = LumenStereoSource()

// On an analysis queue or the main thread
spectrum.pushSpectrum(magnitudes, sampleRate: 48_000)
meters.push(peaks: [left, right])
stereo.push(left: leftSamples, right: rightSamples)

// In the UI
LumenScope("Spectrum", source: spectrum, mode: .bars)
LumenMeter("Master", source: meters)
LumenVectorscope(source: stereo)
```

The `push` methods also take `UnsafeBufferPointer<Float>`, so you can pass audio buffers without copying them into arrays.

There are two kinds of push. The array versions wait for the lock and allocate, so they are for analysis queues and the main thread. The pointer versions are for the audio thread: they never wait and never allocate, they return `Bool`, and they return `false` when a block was skipped because the view was reading at that moment (the lock was held then). Meters show the highest peak since their last frame.

```swift
engine.mainMixerNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, _ in
    guard let channels = buffer.floatChannelData else { return }
    meters.push(channelData: channels,
                channelCount: Int(buffer.format.channelCount),
                frameCount: Int(buffer.frameLength))
}
```

A `LumenScopeSource` for blocks above 8192 samples or bins is made with `LumenScopeSource(capacity:)`.

## UIKit and AppKit

Each control has a platform view that subclasses `LumenControlView` (a `UIView` on iOS, an `NSView` on macOS):

```swift
let knob = LumenKnobView(frame: CGRect(x: 0, y: 0, width: 96, height: 96))
knob.label = "Gain"
knob.range = 0...1
knob.value = 0.5
knob.defaultValue = 0.5
knob.style = .ember
knob.onValueChange = { value in print(value) }
view.addSubview(knob)
```

`LumenTooltip.show(_:from:style:)` and `LumenToastCenter.show(_:from:style:onDismiss:)` give UIKit and AppKit code the tooltip and toast.

- Without a style, a view follows the light or dark appearance of its window automatically. Setting `style` turns `usesAutomaticStyle` off for that view; set `usesAutomaticStyle = true` to turn automatic light and dark back on.
- Reduce Motion is manual: read the system setting (`UIAccessibility.isReduceMotionEnabled` on iOS, `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` on macOS), set `reduceMotion` on the views, and re-apply it when the setting changes (`UIAccessibility.reduceMotionStatusDidChangeNotification`).
- 120 Hz: ProMotion iPhones limit apps to 60 fps unless `Info.plist` sets `CADisableMinimumFrameDurationOnPhone` to `YES`.

[Demo/LumenUIKitDemo](Demo/LumenUIKitDemo) is a UIKit app with eight small view controllers to copy (not the same examples as the SwiftUI demo).

## Interaction and accessibility

- Knobs and sliders: drag to change, double-tap or double-click to reset to the default value. On macOS, hold Shift for fine control; the scroll wheel works too.
- Every control is accessible on iOS and macOS: adjustable values, labels from the title you pass, custom actions for menus, tabs and segments.
- `isEnabled` dims a control and ignores input; `.disabled(true)` sets it in SwiftUI.
- Reduce Motion turns off decorative motion while keeping state changes visible.

## Custom shaders

Every fragment shader is chosen by name through `LumenStyle`, so you can replace the look of any control:

1. Write a fragment function with the same inputs as the built-in one: `constant LUControlUniforms &u [[buffer(0)]]` plus the control's info struct at `buffer(1)`. The structs are defined in `Sources/LumenUIShaderTypes/include/LumenShaderTypes.h`, and the SDF and compositing helpers are in `LumenShaderCommon.h`.
2. Register your library: `LumenRenderer.shared.register(library:)` for a precompiled `MTLLibrary`, or `try LumenRenderer.shared.registerLibrary(source:)` to compile Metal source at runtime. Registered libraries are searched before the built-in one.
3. Set the matching style field, for example `style.knobFragment = "my_knob_fragment"`. Buttons use `buttonFragmentPrefix` and menus `menuFragmentPrefix` to swap a whole set.

Source compiled at runtime can't `#include` the package headers, so copy the struct definitions it uses into the source, unchanged: the layout must match what Swift writes.

The info structs are not a stable API yet and may change between 0.x releases.

## Architecture

```
Sources/
├── LumenUIShaderTypes/            C target shared by Swift and Metal
│   └── include/
│       ├── LumenShaderTypes.h     LUControlUniforms + one info struct per control
│       ├── LumenShaderCommon.h    SDF, coverage, compositing and glow helpers (Metal only)
│       └── LumenMenuCommon.h      helpers shared by the five menu looks
└── LumenUI/
    ├── Core/
    │   ├── LumenRenderer          device, queue, shader libraries, render and compute pipeline caches
    │   ├── LumenFrameScheduler    one display link per screen, on-demand rendering, one command buffer per frame
    │   ├── LumenMetalView         CAMetalLayer-backed UIView / NSView base class
    │   ├── LumenControlView       style, enabled, animated pressed and hover
    │   ├── LumenGlyphs            Core Text shaping → GPU distance-field glyph atlas → text masks
    │   ├── LumenTextMask, LumenTextAtlas   label masks built from LumenGlyphs
    │   ├── LumenIconAtlas         SF Symbols → texture atlas
    │   ├── LumenOverlay           window-level host for menus, tooltips and toasts
    │   ├── LumenOffscreen         off-screen rendering (tests, snapshots)
    │   └── LumenDiagnostics       frame statistics and signposts
    ├── Controls/                  platform views (gestures, hit testing, animation, accessibility) and models
    ├── SwiftUI/                   SwiftUI wrappers
    ├── Style/LumenStyle           colours, shader names, .lumenStyle(_:)
    ├── Shaders/                   .metal files: one per control, plus shared ones
    │                              (LumenVariantSliders, LumenCurveEditor, LumenText, LumenAnalysisKernels)
    └── LumenUI.docc/              DocC documentation
```

- A view renders only when its state changes or an animation is running; the display link pauses when nothing moves. All views on a screen that need a frame are encoded into one command buffer.
- Labels are drawn from a shared glyph distance-field atlas that a compute kernel fills from Core Text outlines. Vectorscope persistence and waveform column summaries are compute kernels too.
- Accessibility lives in the platform views, so UIKit and AppKit users get it as well.

### What is not Metal

- **SF Symbols.** Apple gives no access to their outlines, so the system draws each symbol once into an icon atlas; the shaders then sample it like any other texture.
- **Text editing in `LumenTextField`.** The shader draws the field, label, focus glow and error state; a transparent system text field on top does the editing, so the keyboard, input methods, selection, autocorrect and VoiceOver behave as usual.

## Performance

- `LumenDiagnostics.isEnabled = true` reports frames per second, views per frame, and CPU and GPU time per frame through `LumenDiagnostics.onStatistics`, about once a second.
- LumenUI emits "Frame" and "View" signpost intervals (subsystem `LumenUI`, category `Rendering`). Record them with the os_signpost or Metal System Trace template in Instruments.
- `PerformanceTests` measures GPU time per control, the main-thread cost of encoding 100 controls, and label rebuilds on resize. `scripts/ci.sh perf` runs them in Release.
- Hidden controls (not in a window, under a hidden ancestor, or scrolled out of sight) and idle controls (live, but with no new data and no animation running) are not drawn.

## Tests and CI

`Tests/LumenUITests` runs with ⌘U in Xcode (open `Package.swift`) or with `scripts/ci.sh test-macos` and `scripts/ci.sh test-ios`.

- **Values:** clamping, steps, ordering, envelope limits, colour conversion, curve maths, audio sources.
- **Shaders:** every fragment a style names exists and builds a pipeline, and Metal reflection confirms that each info struct has the same size in Swift and Metal.
- **Rendering:** every control is drawn off screen and must draw something, keep its corners clear, react to value and enabled changes, and render the same way twice.
- **Snapshots:** each render is compared with a reference PNG in `Tests/LumenUITests/__Snapshots__/<platform>-<GPU>/`. See the README in that folder for re-recording.
- **Documentation examples:** `DocumentationExamples.swift` holds the code shown in this README and in the DocC articles, so an API change that breaks an example breaks the build.

GPU tests skip themselves on machines without Metal. The GitHub workflow in `.github/workflows/ci.yml` runs the tests on macOS and the iOS Simulator and builds both demo apps. It leaves out the snapshot comparisons, because its machines have a different GPU from the reference images.

## Demo apps

`Demo/LumenDemo` is a multiplatform SwiftUI app (iOS and macOS) that uses the package from this folder. A sidebar lists every control by group; each page shows the controls live, with the code that makes them. The Display button in the toolbar sets enabled state, light mode and control size for every page. The Stress test page animates a grid of controls with a live frame-rate readout.

[Demo/LumenUIKitDemo](Demo/LumenUIKitDemo) is a UIKit app (bundle identifier `art.polytonic.LumenUIKitDemo`) with eight small view controllers to copy. Pass the launch argument `--page ID` to open one directly: `knobs`, `mixer`, `settings`, `form`, `scope`, `styles`, `menus`, `performance`.

## Documentation

The package contains a DocC catalogue (`Sources/LumenUI/LumenUI.docc`). In Xcode, choose Product > Build Documentation to open it in the documentation window: a getting-started guide, one article per group of controls, styling, audio data, UIKit and AppKit, custom shaders and performance.

Release notes are in [CHANGELOG.md](CHANGELOG.md).

## License

LumenUI is released under the MIT License. See [LICENSE](LICENSE).
