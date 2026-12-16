# LumenUI

Metal-rendered UI controls for iOS 17+ and macOS 14+, usable from SwiftUI, UIKit and AppKit.

Every control is drawn entirely by a fragment shader using signed distance fields: shapes, glows, bevels, text and icons. Nothing is drawn with Core Animation layers or images, so controls stay sharp at any size and animate on the GPU.

![LumenUI controls: EQ, knob, colour wheel, vectorscope, tuner, liquid gauge, XY pad, sequencer, waveform editor, stomp switch, meter, piano, fretboard, tab bar, segmented picker, button and progress ring](Docs/hero.png)

<sub>Every control above is a real render from the test suite.</sub>

## Controls

| Group | SwiftUI view | Notes |
|---|---|---|
| **Audio** | `LumenKnob` | Rotary knob with optional steps and value labels around it |
| | `LumenSlider` | Horizontal or vertical, resizable, optional steps |
| | `LumenLiquidSlider`, `LumenStringSlider` | A bubble through a tube of liquid that sloshes; a string that bends and vibrates |
| | `LumenRulerSlider`, `LumenSteppedSlider` | Ticks under a centre line with fling and snap; labelled stops with detents |
| | `LumenScrubber`, `LumenGradientSlider` | Waveform seek bar with a lens; gradient track with a color loupe |
| | `LumenArcSlider`, `LumenBipolarSlider`, `LumenBarsSlider` | Glowing arc with the value inside; centre-out pan/trim that catches at zero; rising bars |
| | `LumenXYPad` | Two-axis pad with trail, grid, optional spring-back |
| | `LumenWheel` | Pitch-bend (springs to centre) or modulation wheel |
| | `LumenEnvelopeEditor` | Draggable ADSR curve with optional playhead |
| | `LumenScope` | Spectrum bars, spectrum line or waveform, fed by `LumenScopeSource` |
| | `LumenMeter` | Segmented level meter with peak hold and clip light, fed by `LumenMeterSource` |
| **Switches** | `LumenToggle` | Pill toggle |
| | `LumenStompButton` | Guitar-pedal footswitch, latching or momentary |
| **Buttons** | `LumenButton` | Variants `.ripple`, `.aurora`, `.jelly`, `.keycap`, `.magnetic` (leans toward the pointer), `.neon` (flickering glass tube), `.arcade` (lit dome in a chrome ring); optional loading/done phase |
| | `LumenHoldButton` | Hold to confirm |
| | `LumenSlideToConfirm` | Drag the thumb to the end; it stretches like liquid and springs back if let go early |
| | `LumenSplitButton` | Main action plus an arrow segment that opens a Lumen menu |
| | `LumenCooldownButton` | Light traces the border while it waits, with a countdown title |
| | `LumenDissolveButton` | Breaks into particles after a destructive action |
| | `LumenActionButton` | Floating button that fans out into actions with a gooey bridge; stretches into a labelled pill on hover |
| | `LumenTransport` | Play/pause morph, stop, record (pulsing), rewind and forward, joined or separate |
| | `LumenIconToggle` | Heart or star with a particle burst |
| | `LumenKeycap` | Latching keycap |
| **General** | `LumenProgressRing` | Determinate with percentage, or indeterminate |
| | `LumenSegmentedPicker` | Liquid pill that stretches between segments |
| | `LumenRangeSlider` | Two thumbs, draggable range, value labels |
| | `LumenColorWheel` | Hue ring plus saturation/brightness disc, loupe while dragging |
| | `LumenLiquidGauge` | Capsule or circle filled with liquid, optional device tilt (iOS) |
| | `LumenRadialMenu` | Gooey petals that pop out from a centre button |
| | `LumenTabBar` | Gooey bubble that flows between tabs |
| | `LumenMenu`, `LumenPicker` | Popup menus in five looks: liquid, spotlight, fan, unfold, drum |
| | `.lumenTooltip(_:)` | Bubble that grows out of its arrow, after a hover or long press |
| | `.lumenToast(_:)` | Drops in from the top with squash and stretch, glows by kind, counts down |
| | `LumenListRow` | Icon tile, subtitle, accessories, press ripple, selection bar, swipe actions, grouped corners |
| | `LumenStepper` | −/+ with a rolling value, accelerating hold-to-repeat, a bump at the limits |
| | `LumenTextField` | Floating label, focus bloom, a light that follows the caret, error shake |
| **Instruments** | `LumenPiano` | Keys dip and glow by velocity, light above the key, multi-touch, MIDI display |
| | `LumenEQ` | Parametric EQ: exact per-pixel response from biquads, live spectrum, drag nodes |
| | `LumenSequencer` | Steps pop, flash on the playhead, velocity bars, paint and velocity drags |
| | `LumenFretboard` | Real fret spacing, strings vibrate from the fretted note, scale marks, strumming |
| **Curves** | `LumenEasingEditor`, `LumenSplineEditor` | Cubic-Bézier timing with a live preview; free points on a smooth curve |
| | `LumenToneCurveEditor`, `LumenAutomationLane` | RGB and channel curves over a histogram; breakpoints with bendable segments and a playhead |
| | `LumenWaveshaper`, `LumenVelocityCurve`, `LumenSpringEditor` | Drive-shaped transfer with signal in and out; MIDI velocity response; spring response with a bouncing preview |
| | `LumenPenPath` | A small pen tool: anchors, curve handles, closed and filled paths. The maths is public in `LumenEasing` and `LumenCurveMath` |
| **Analysis** | `LumenTuner` | Strobe tuner: stripes drift with the cents error and stand still in tune, chromatic or per string |
| | `LumenPadGrid` | Up to 64 pads lit by velocity and pressure, halos, ripples through neighbours, pulsing loops |
| | `LumenWaveformEditor` | Peak and RMS from a min/max summary, zoom to single samples, selection, loop, playhead |
| | `LumenVectorscope` | Phosphor goniometer with persistence and bloom, phase-correlation meter (`LumenStereoSource`) |

Text is drawn by Metal too. Core Text only shapes it (which glyphs, where) and hands over the glyph outlines; a compute kernel turns each outline into a signed distance field in a shared atlas, and a render pass draws the labels from it. Vectorscope persistence and waveform column summaries also run as compute kernels. Two things are not Metal: SF Symbols, which are drawn once into an icon atlas by the system because Apple offers no outline access to them, and the text field described next.

The text field is the one control that is not pure Metal: the shader draws everything around the text, and a transparent system text field on top does the editing, so the keyboard, input methods, selection, autocorrect and VoiceOver behave as usual.

Each control also has a platform view (`LumenKnobView`, `LumenSliderView`, …) for UIKit and AppKit, and its own shader file in `Shaders/`.

## Usage

### SwiftUI

```swift
import LumenUI

@State private var gain = 0.5
@State private var tab = 0

LumenKnob("Gain", value: $gain, defaultValue: 0.5)
    .frame(width: 96, height: 96)

LumenTabBar(selection: $tab, items: [
    LumenTabItem("Home", systemImage: "house.fill"),
    LumenTabItem("Search", systemImage: "magnifyingglass"),
])
.frame(height: 96)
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

### Audio data

Scopes and meters read from a thread-safe source that you push to from any thread, for example an audio tap:

```swift
let spectrum = LumenScopeSource()
let meters = LumenMeterSource()

spectrum.pushSpectrum(magnitudes, sampleRate: 48_000)
meters.push(peaks: [left, right])

LumenScope(source: spectrum, mode: .bars)
LumenMeter(source: meters, orientation: .vertical)
```

### Interaction

- Knobs and sliders: drag to change, double-tap or double-click to reset to the default value. On macOS, Shift gives fine control and the scroll wheel works.
- All controls support accessibility on iOS and macOS (adjustable values, custom actions for menus, tabs and segments), `isEnabled`, and Reduce Motion.

## Styling

`LumenStyle` holds the colours and the shader name for each control:

- `accent`: the active colour (fills, glows, selection)
- `track`: unfilled tracks and grooves
- `body`: control surfaces
- `labelColor`: text and idle icons
- `warningColor`, `clipColor`: meter zones and the hold button

Presets: `.default`, `.light`, `.neon`, `.ember`.

```swift
// Whole subtree
.lumenStyle(.ember)

// Keep a preset, change only the accent
.lumenStyle(.neon.accent(.pink))

// Fully custom
.lumenStyle(LumenStyle(accent: .purple, track: .white.opacity(0.1), body: .black))
```

When no style is set, controls use `LumenStyle.automatic(for:)`: `.default` in dark mode, `.light` in light mode, with the app's accent colour (the AccentColor asset, or system blue). SwiftUI's `.tint(...)` isn't readable from outside SwiftUI, so set the AccentColor asset or use `.accent(...)` instead.

### Custom shaders

Write a fragment function that takes `constant LUControlUniforms &u [[buffer(0)]]` (plus the control's info struct, see `LumenShaderTypes.h`), register it with `LumenRenderer.shared.register(library:)` or `registerLibrary(source:)`, and set the matching style field, e.g. `style.knobFragment`. Buttons use `buttonFragmentPrefix` to swap the whole set.

## Architecture

```
Sources/
├── LumenUIShaderTypes/          C target shared by Swift and Metal
│   └── include/
│       ├── LumenShaderTypes.h   LUControlUniforms + one info struct per control
│       └── LumenShaderCommon.h  SDF, compositing and glow helpers (Metal only)
└── LumenUI/
    ├── Core/
    │   ├── LumenRenderer        device, queue, shader libraries, pipeline cache
    │   ├── LumenFrameScheduler  one display link, on-demand rendering, one command buffer per frame
    │   ├── LumenMetalView       CAMetalLayer-backed UIView / NSView base
    │   ├── LumenControlView     style, enabled, animated pressed / hover
    │   ├── LumenGlyphs          glyph outlines → GPU distance-field atlas → text masks
    │   ├── LumenTextMask        text masks for labels (drawn by LumenGlyphs)
    │   └── LumenIconAtlas       SF Symbols → texture atlas
    ├── Controls/                platform views: gestures, hit testing, animation, accessibility
    ├── SwiftUI/                 SwiftUI wrappers + LumenDemoView preview
    ├── Style/LumenStyle         colours, shader names, .lumenStyle(_:) modifier
    └── Shaders/                 one .metal file per control
```

- Rendering happens only when state changes or an animation is running; the display link pauses otherwise. All views that need a frame are encoded into a single command buffer.
- Text and icons are rasterised once into single-channel textures and sampled by the shaders, so labels still render inside the Metal pass.
- Accessibility lives in the platform views, so it works for UIKit and AppKit users too.

## Building

Open `Package.swift` in Xcode, which compiles the `.metal` files into the package's default library. `swift build` on the command line does not compile Metal shaders.

## Tests

`Tests/LumenUITests` runs with ⌘U in Xcode (open `Package.swift`) or `scripts/ci.sh`:

- **Values:** clamping, steps, ordering, envelope limits, colour conversion, styles, audio sources.
- **Shaders:** every fragment a style names exists and builds a pipeline, and Metal's reflection confirms that `LUControlUniforms` and each control's info struct have the same size in Swift and Metal.
- **Rendering:** every control is drawn off screen and must draw something, keep the corners of its view clear (no glow boxes), react to value and enabled changes, and render the same way twice.
- **Snapshots:** each render is compared with a reference PNG in `Tests/LumenUITests/__Snapshots__/<platform>-<GPU>/`. Missing references are recorded and the test is skipped; commit them. See the README in that folder for re-recording.

GPU tests skip themselves on machines without Metal.

## Performance

- `LumenDiagnostics.isEnabled = true` reports frames per second, views per frame, CPU and GPU time per frame through `LumenDiagnostics.onStatistics` about once a second. The demo's stress tab shows it.
- Lumen emits "Frame" and "View" signpost intervals (subsystem `LumenUI`, category `Rendering`); record with the os_signpost or Metal System Trace template in Instruments.
- `PerformanceTests` measures GPU time per control (a table attached to the test result), main-thread cost of encoding 100 controls, and label rebuilds on resize. `scripts/ci.sh perf` runs them in Release.

## CI

`.gitlab-ci.yml` runs the tests on macOS and the iOS Simulator, builds the demo app, and runs the performance tests on the default branch (manual on other branches). All jobs call `scripts/ci.sh`. It needs a macOS runner: by default a self-hosted gitlab-runner tagged `macos`; the file shows how to switch to GitLab-hosted macOS runners. Result bundles are kept as job artifacts.

## Demo app

`Demo/LumenDemo.xcodeproj` is a multiplatform app (iOS and macOS) that uses the package locally. It has one tab per control group, a shared settings bar (Enabled, Size, Light mode), a synthetic audio signal for the scope and meters, and a stress test that animates a grid of controls with an fps readout.

## License

LumenUI is released under the MIT License. See [LICENSE](LICENSE).
