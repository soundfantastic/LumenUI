# Changelog

All notable changes to LumenUI are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [Semantic Versioning](https://semver.org). Before 1.0, minor versions may contain breaking changes; they are called out under **Changed**.

## [Unreleased]

## [0.1.0] - 2026-12-18

First public release.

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

[Unreleased]: https://gitlab.com/polytonic/lumenui/-/compare/0.1.0...main
[0.1.0]: https://gitlab.com/polytonic/lumenui/-/tags/0.1.0
