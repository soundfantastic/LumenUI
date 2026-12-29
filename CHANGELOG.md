# Changelog

All notable changes to LumenUI are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [Semantic Versioning](https://semver.org). Before 1.0, minor versions may contain breaking changes; they are called out under **Changed**.

## [Unreleased]

## [0.2.1] - 2026-12-29

### Fixed

- On iPhone and iPad, a scroll view no longer takes over a drag on a control. A quick swipe up or down over a horizontal slider, or over an empty part of an editor, still scrolls the page.
- List rows no longer stop the page from scrolling.

## [0.2.0] - 2026-12-29

### Added

- The UIKit example app, `Demo/LumenUIKitDemo`.
- `usesAutomaticStyle` on the platform views.
- `LumenMeterSource.push(channelData:channelCount:frameCount:)`.
- `LumenScopeSource(capacity:)` for blocks larger than the default.
- `Demo/LumenDemos.xcworkspace`, which opens both demo apps together.
- Pictures of every group of controls in the README.

### Changed

- UIKit and AppKit views without a style follow light and dark mode, and tooltips and toasts do likewise.
- Pointer pushes skip a block instead of waiting for it, and return `Bool`.
- Hidden and idle controls are not drawn.
- The segmented control has a light track in light styles.
- The demo apps use Lumen controls for their own settings too.

### Fixed

- Controls on a second screen, or after a screen is added or removed, no longer freeze: each screen now drives its own display link.
- Registering a custom shader library now takes effect immediately instead of leaving stale rendering and text.
- Assigning a control the value, range or formatter it already has no longer rebuilds its labels or redraws it, and list rows now size correctly when a subtitle appears or disappears.
- Disabling a knob, slider or slide-to-confirm control in the middle of a drag now ends the drag cleanly, and a cancelled slide never confirms.
- Meters no longer miss short peaks and clips between two frames.
- The EQ spectrum follows a new frequency range without new audio.
- The SwiftUI demo no longer crashes on iPhone when opening a page, and its pages fit the screen.

## [0.1.0] - 2026-12-18

First version.

### Added

- **Rendering core:** `LumenRenderer`, `LumenMetalView` and `LumenControlView`, a shared frame scheduler that renders on demand and encodes every view of a frame into one command buffer, and `LumenStyle` with the `.default`, `.light`, `.neon` and `.ember` presets.
- **GPU text:** Core Text shapes labels; a compute kernel turns glyph outlines into signed distance fields in a shared atlas that every control samples.
- **Sliders and knobs:** `LumenKnob`, `LumenSlider`, `LumenRangeSlider`, `LumenXYPad`, `LumenWheel`, `LumenStepper`, and nine slider shapes: `LumenLiquidSlider`, `LumenStringSlider`, `LumenRulerSlider`, `LumenSteppedSlider`, `LumenScrubber`, `LumenGradientSlider`, `LumenArcSlider`, `LumenBipolarSlider`, `LumenBarsSlider`.
- **Audio and analysis:** `LumenScope`, `LumenMeter`, `LumenEnvelopeEditor`, `LumenEQ`, `LumenTuner`, `LumenWaveformEditor`, `LumenVectorscope`, and the thread-safe sources `LumenScopeSource`, `LumenMeterSource` and `LumenStereoSource`.
- **Instruments:** `LumenPiano`, `LumenSequencer`, `LumenFretboard`, `LumenPadGrid`.
- **Buttons and switches:** `LumenButton` (ripple, aurora, jelly, keycap, magnetic, neon and arcade variants, with loading and done phases), `LumenHoldButton`, `LumenSlideToConfirm`, `LumenCooldownButton`, `LumenDissolveButton`, `LumenSplitButton`, `LumenActionButton`, `LumenTransport`, `LumenIconToggle`, `LumenKeycap`, `LumenToggle`, `LumenStompButton`.
- **Curve editors:** `LumenEasingEditor`, `LumenSplineEditor`, `LumenToneCurveEditor`, `LumenAutomationLane`, `LumenWaveshaper`, `LumenVelocityCurve`, `LumenSpringEditor`, `LumenPenPath`, with the models `LumenEasing`, `LumenToneCurves`, `LumenAutomationPoint`, `LumenPenAnchor` and `LumenCurveMath`.
- **Navigation, input and feedback:** `LumenSegmentedPicker`, `LumenTabBar`, `LumenRadialMenu`, `LumenMenu` and `LumenPicker` in five looks, `LumenListRow`, `LumenTextField`, `LumenColorWheel`, `LumenProgressRing`, `LumenLiquidGauge`, and the `.lumenTooltip(_:)` and `.lumenToast(_:)` modifiers.
- A platform view for every control, for UIKit and AppKit.
- Accessibility for every control on iOS and macOS, `isEnabled` and Reduce Motion support.
- `LumenDiagnostics` frame statistics and os_signpost intervals.
- Tests: value, shader-layout, rendering and per-GPU snapshot tests, performance tests, compiled documentation examples, and `scripts/ci.sh` with a GitLab CI configuration.
- DocC documentation, a multiplatform demo app, and this changelog.

[Unreleased]: https://github.com/soundfantastic/LumenUI/compare/0.2.1...main
[0.2.1]: https://github.com/soundfantastic/LumenUI/compare/0.2.0...0.2.1
[0.2.0]: https://github.com/soundfantastic/LumenUI/compare/0.1.0...0.2.0
[0.1.0]: https://github.com/soundfantastic/LumenUI/releases/tag/0.1.0
