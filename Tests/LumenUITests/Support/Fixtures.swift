import XCTest
import Metal
@testable import LumenUI

/// Skips the test when the machine has no Metal device (some CI VMs).
/// Lumen views touch `LumenRenderer.shared`, which needs one.
func requireMetal() throws {
    try XCTSkipIf(MTLCreateSystemDefaultDevice() == nil, "No Metal device available")
}

/// One control in a fixed, representative state.
struct ControlFixture {
    let name: String
    let size: CGSize
    /// Full-bleed controls (plain list rows) draw into their corners on purpose.
    var fillsBounds = false
    let make: @MainActor () -> LumenControlView
}

@MainActor
enum Fixtures {

    private static func prepare<V: LumenControlView>(_ view: V) -> V {
        view.reduceMotion = true
        view.style = .default
        return view
    }

    static let items = [
        LumenRadialItem("Copy", systemImage: "doc.on.doc"),
        LumenRadialItem("Share", systemImage: "square.and.arrow.up"),
        LumenRadialItem("Like", systemImage: "heart"),
        LumenRadialItem("Delete", systemImage: "trash"),
    ]

    static let all: [ControlFixture] = [
        ControlFixture(name: "knob", size: CGSize(width: 120, height: 120)) {
            let v = prepare(LumenKnobView(frame: .zero))
            v.value = 0.65
            return v
        },
        ControlFixture(name: "knob-labels", size: CGSize(width: 140, height: 140)) {
            let v = prepare(LumenKnobView(frame: .zero))
            v.range = 0...10
            v.steps = 11
            v.labels = .values(count: 6)
            v.value = 7
            return v
        },
        ControlFixture(name: "slider", size: CGSize(width: 220, height: 40)) {
            let v = prepare(LumenSliderView(frame: .zero))
            v.value = 0.4
            return v
        },
        ControlFixture(name: "slider-vertical", size: CGSize(width: 40, height: 180)) {
            let v = prepare(LumenSliderView(frame: .zero))
            v.axis = .vertical
            v.steps = 9
            v.value = 0.75
            return v
        },
        ControlFixture(name: "toggle", size: CGSize(width: 64, height: 40)) {
            let v = prepare(LumenSwitchView(frame: .zero))
            v.isOn = true
            return v
        },
        ControlFixture(name: "stomp", size: CGSize(width: 80, height: 96)) {
            let v = prepare(LumenSwitchView(frame: .zero))
            v.variant = .stomp
            v.isOn = true
            return v
        },
        ControlFixture(name: "xypad", size: CGSize(width: 180, height: 180)) {
            let v = prepare(LumenXYPadView(frame: .zero))
            v.setPosition(x: 0.3, y: 0.7)
            return v
        },
        ControlFixture(name: "wheel", size: CGSize(width: 48, height: 160)) {
            let v = prepare(LumenWheelView(frame: .zero))
            v.value = 0.6
            return v
        },
        ControlFixture(name: "envelope", size: CGSize(width: 260, height: 140)) {
            prepare(LumenEnvelopeView(frame: .zero))
        },
        ControlFixture(name: "scope", size: CGSize(width: 260, height: 120)) {
            let v = prepare(LumenScopeView(frame: .zero))
            let source = LumenScopeSource()
            source.pushLevels((0..<48).map { Float(0.15 + 0.8 * abs(sin(Double($0) * 0.31))) })
            v.source = source
            return v
        },
        ControlFixture(name: "meter", size: CGSize(width: 40, height: 180)) {
            let v = prepare(LumenMeterView(frame: .zero))
            let source = LumenMeterSource()
            source.push(peaks: [0.4, 0.8])
            v.source = source
            return v
        },
        ControlFixture(name: "progress", size: CGSize(width: 100, height: 100)) {
            let v = prepare(LumenProgressRingView(frame: .zero))
            v.value = 0.42
            return v
        },
        ControlFixture(name: "button-ripple", size: CGSize(width: 200, height: 52)) {
            button(.ripple)
        },
        ControlFixture(name: "button-aurora", size: CGSize(width: 200, height: 52)) {
            button(.aurora)
        },
        ControlFixture(name: "button-jelly", size: CGSize(width: 200, height: 52)) {
            button(.jelly)
        },
        ControlFixture(name: "button-hold", size: CGSize(width: 200, height: 52)) {
            button(.holdToConfirm)
        },
        ControlFixture(name: "button-burst", size: CGSize(width: 64, height: 64)) {
            let v = button(.burst)
            v.isOn = true
            return v
        },
        ControlFixture(name: "button-keycap", size: CGSize(width: 72, height: 72)) {
            button(.keycap)
        },
        ControlFixture(name: "button-magnetic", size: CGSize(width: 200, height: 60)) {
            button(.magnetic)
        },
        ControlFixture(name: "button-neon", size: CGSize(width: 200, height: 64)) {
            let v = button(.neon)
            v.title = "PLAY"
            return v
        },
        ControlFixture(name: "button-arcade", size: CGSize(width: 96, height: 96)) {
            let v = button(.arcade)
            v.title = "FIRE"
            return v
        },
        ControlFixture(name: "button-cooldown", size: CGSize(width: 200, height: 52)) {
            let v = button(.cooldown)
            v.title = "Resend code"
            v.cooldownDuration = 30
            v.cooldownTitle = { "Resend in \($0) s" }
            v.startCooldown()
            return v
        },
        ControlFixture(name: "button-dissolve", size: CGSize(width: 160, height: 52)) {
            let v = button(.dissolve)
            v.title = "Delete"
            return v
        },
        ControlFixture(name: "slide-to-confirm", size: CGSize(width: 280, height: 52)) {
            let v = prepare(LumenSlideButtonView(frame: .zero))
            v.title = "Slide to delete"
            return v
        },
        ControlFixture(name: "split-button", size: CGSize(width: 170, height: 40)) {
            let v = prepare(LumenPopupButtonView(frame: .zero))
            v.title = "Export"
            v.items = menuItems
            v.primaryAction = {}
            return v
        },
        ControlFixture(name: "action-button-open", size: CGSize(width: 240, height: 200)) {
            let v = prepare(LumenActionButtonView(frame: .zero))
            v.title = "New"
            v.items = Array(items.prefix(3))
            v.open()
            return v
        },
        curveEditor(.easing) { $0.easing = .overshoot },
        curveEditor(.spline),
        curveEditor(.toneCurve) {
            $0.toneCurves = LumenToneCurves(rgb: [CGPoint(x: 0, y: 0), CGPoint(x: 0.3, y: 0.22), CGPoint(x: 0.7, y: 0.8), CGPoint(x: 1, y: 1)],
                                            red: [CGPoint(x: 0, y: 0.05), CGPoint(x: 0.5, y: 0.6), CGPoint(x: 1, y: 1)])
            $0.histogram = (0..<64).map { i in Float(exp(-pow((Double(i) - 22) / 10, 2)) * 0.8 + exp(-pow((Double(i) - 45) / 7, 2)) * 0.55 + 0.05) }
        },
        curveEditor(.automation) {
            $0.automation = [LumenAutomationPoint(time: 0, value: 0.2), LumenAutomationPoint(time: 0.3, value: 0.8, bend: 0.6),
                             LumenAutomationPoint(time: 0.6, value: 0.4, bend: -0.5), LumenAutomationPoint(time: 1, value: 0.9)]
            $0.playhead = 0.45
        },
        curveEditor(.waveshaper) { $0.drive = 3.5 },
        curveEditor(.velocity) { $0.velocityBend = 0.4 },
        curveEditor(.spring) { $0.damping = 0.3 },
        curveEditor(.pen) {
            $0.penAnchors = [LumenPenAnchor(CGPoint(x: 0.2, y: 0.3), handle: CGVector(dx: 0.1, dy: 0.2)),
                             LumenPenAnchor(CGPoint(x: 0.5, y: 0.8)),
                             LumenPenAnchor(CGPoint(x: 0.8, y: 0.35), handle: CGVector(dx: 0, dy: -0.2))]
            $0.isPathClosed = true
        },
        variantSlider(.liquid, value: 0.6),
        variantSlider(.string, value: 0.4),
        variantSlider(.ruler, value: 12.5, configure: { $0.range = 0...45; $0.step = 0.5; $0.format = { String(format: "%.1f°", $0) } }),
        variantSlider(.stepped, value: 2, configure: { $0.stops = ["Off", "Low", "Mid", "High", "Max"] }),
        variantSlider(.scrubber, value: 0.35, configure: { $0.waveform = waveformSamples; $0.format = { _ in "0:42" } }),
        variantSlider(.gradient, value: 0.55),
        variantSlider(.arc, value: 120, height: 170, configure: { $0.range = 0...200; $0.unit = "km/h" }),
        variantSlider(.bipolar, value: -0.4, configure: { $0.range = -1...1; $0.format = { String(format: "L %.0f", abs($0) * 100) } }),
        variantSlider(.bars, value: 0.7),
        ControlFixture(name: "transport", size: CGSize(width: 220, height: 64)) {
            let v = prepare(LumenTransportView(frame: .zero))
            v.buttons = [.rewind, .play, .stop, .record, .forward]
            v.isPlaying = true
            v.isRecording = true
            return v
        },
        ControlFixture(name: "segmented", size: CGSize(width: 260, height: 36)) {
            let v = prepare(LumenSegmentedView(frame: .zero))
            v.titles = ["Day", "Week", "Month"]
            v.selectedIndex = 1
            return v
        },
        ControlFixture(name: "range-slider", size: CGSize(width: 260, height: 56)) {
            let v = prepare(LumenRangeSliderView(frame: .zero))
            v.setValues(lower: 0.2, upper: 0.7)
            return v
        },
        ControlFixture(name: "color-wheel", size: CGSize(width: 200, height: 200)) {
            prepare(LumenColorWheelView(frame: .zero))
        },
        ControlFixture(name: "gauge", size: CGSize(width: 120, height: 160)) {
            let v = prepare(LumenGaugeView(frame: .zero))
            v.value = 0.6
            return v
        },
        ControlFixture(name: "radial-menu", size: CGSize(width: 220, height: 220)) {
            let v = prepare(LumenRadialMenuView(frame: .zero))
            v.items = items
            return v
        },
        ControlFixture(name: "tab-bar", size: CGSize(width: 340, height: 84)) {
            let v = prepare(LumenTabBarView(frame: .zero))
            v.items = items
            v.selectedIndex = 1
            return v
        },
        ControlFixture(name: "popup-button", size: CGSize(width: 150, height: 34)) {
            let v = prepare(LumenPopupButtonView(frame: .zero))
            v.title = "Options"
            v.items = menuItems
            return v
        },
        menuFixture(.liquid),
        menuFixture(.spotlight),
        menuFixture(.fan),
        menuFixture(.unfold),
        menuFixture(.drum),
        tooltipFixture(),
        toastFixture(),
        ControlFixture(name: "piano", size: CGSize(width: 360, height: 140)) {
            let v = prepare(LumenPianoView(frame: .zero))
            v.lowestNote = 48
            v.keyCount = 25
            v.scale = [0, 2, 4, 5, 7, 9, 11]
            v.root = 0
            v.noteOn(60, velocity: 0.9)
            v.noteOn(64, velocity: 0.6)
            v.noteOn(66, velocity: 1)
            return v
        },
        ControlFixture(name: "eq", size: CGSize(width: 360, height: 200)) {
            let v = prepare(LumenEQView(frame: .zero))
            v.bands = [LumenEQBand(.lowCut, frequency: 40, q: 0.7),
                       LumenEQBand(frequency: 250, gain: -4, q: 1.2),
                       LumenEQBand(frequency: 2500, gain: 5, q: 0.8),
                       LumenEQBand(.highShelf, frequency: 10_000, gain: 3, q: 0.7)]
            return v
        },
        ControlFixture(name: "sequencer", size: CGSize(width: 360, height: 150)) {
            let v = prepare(LumenSequencerView(frame: .zero))
            v.rowNames = ["Kick", "Snare", "Hat", "Perc"]
            v.pattern = ["1000100010001010", "0000100000001000", "1010101010111010", "0010000100100001"].map { row in
                row.enumerated().map { index, c in LumenStep(c == "1", velocity: index % 4 == 0 ? 1 : 0.6) }
            }
            v.playhead = 4.3
            return v
        },
        ControlFixture(name: "fretboard", size: CGSize(width: 400, height: 150)) {
            let v = prepare(LumenFretboardView(frame: .zero))
            v.scale = [9, 0, 2, 4, 7]
            v.root = 9
            return v
        },
        ControlFixture(name: "row-value", size: CGSize(width: 360, height: 48), fillsBounds: true) {
            let v = prepare(LumenListRowView(frame: .zero))
            v.title = "General"
            v.systemImage = "gear"
            v.accessory = .value("On")
            return v
        },
        ControlFixture(name: "row-subtitle-toggle", size: CGSize(width: 360, height: 60), fillsBounds: true) {
            let v = prepare(LumenListRowView(frame: .zero))
            v.title = "Airplane mode"
            v.subtitle = "Off for 2 hours"
            v.systemImage = "airplane"
            v.iconColor = SIMD4<Float>(1, 0.6, 0.1, 1)
            v.accessory = .toggle(true)
            v.position = .first
            return v
        },
        ControlFixture(name: "row-selected-single", size: CGSize(width: 360, height: 48)) {
            let v = prepare(LumenListRowView(frame: .zero))
            v.title = "Clean"
            v.accessory = .checkmark
            v.isSelected = true
            v.position = .single
            return v
        },
        ControlFixture(name: "row-badge", size: CGSize(width: 360, height: 48), fillsBounds: true) {
            let v = prepare(LumenListRowView(frame: .zero))
            v.title = "Notifications"
            v.systemImage = "bell.fill"
            v.accessory = .badge(3)
            return v
        },
        ControlFixture(name: "row-swiped", size: CGSize(width: 360, height: 60), fillsBounds: true) {
            let v = prepare(LumenListRowView(frame: .zero))
            v.title = "Session invite"
            v.subtitle = "Tomorrow, 10:00"
            v.actions = [LumenRowAction("Delete", systemImage: "trash", isDestructive: true) {},
                         LumenRowAction("Archive", systemImage: "archivebox") {}]
            v.snapSwipeOpen()
            return v
        },
        ControlFixture(name: "stepper", size: CGSize(width: 128, height: 40)) {
            let v = prepare(LumenStepperView(frame: .zero))
            v.range = 0...10
            v.value = 3
            return v
        },
        ControlFixture(name: "stepper-at-minimum", size: CGSize(width: 128, height: 40)) {
            let v = prepare(LumenStepperView(frame: .zero))
            v.range = 0...10
            v.value = 0
            return v
        },
        // Only the Metal chrome is rendered: the typed text belongs to the
        // system text field on top, which offscreen rendering does not draw.
        ControlFixture(name: "text-field-empty", size: CGSize(width: 280, height: 60)) {
            let v = prepare(LumenTextFieldView(frame: .zero))
            v.title = "Email"
            return v
        },
        ControlFixture(name: "text-field-filled", size: CGSize(width: 280, height: 60)) {
            let v = prepare(LumenTextFieldView(frame: .zero))
            v.title = "Email"
            v.text = "hello@example.com"
            return v
        },
        ControlFixture(name: "text-field-invalid", size: CGSize(width: 280, height: 60)) {
            let v = prepare(LumenTextFieldView(frame: .zero))
            v.title = "Email"
            v.text = "hello"
            v.isInvalid = true
            return v
        },
        ControlFixture(name: "tuner", size: CGSize(width: 320, height: 170)) {
            let v = prepare(LumenTunerView(frame: .zero))
            v.targets = [40, 45, 50, 55, 59, 64]
            v.frequency = 110 * pow(2, 6.0 / 1200)
            return v
        },
        ControlFixture(name: "pad-grid", size: CGSize(width: 240, height: 240)) {
            let v = prepare(LumenPadGridView(frame: .zero))
            v.titles = ["Kick", "Snare", "Hat", "Open", "Clap", "Tom", "", "Ride"]
            v.states = [.loaded, .loaded, .loaded, .playing, .loaded, .loaded, .empty, .loaded]
            return v
        },
        ControlFixture(name: "waveform", size: CGSize(width: 360, height: 160)) {
            let v = prepare(LumenWaveformView(frame: .zero))
            v.samples = Fixtures.waveformSamples
            v.selection = 6000...14000
            v.isLooping = true
            v.playhead = 9000
            return v
        },
        ControlFixture(name: "vectorscope", size: CGSize(width: 220, height: 240)) {
            let v = prepare(LumenVectorscopeView(frame: .zero))
            let source = LumenStereoSource()
            let n = 2048
            let left = (0..<n).map { Float(sin(Double($0) * 0.031) * 0.6) }
            let right = (0..<n).map { Float(sin(Double($0) * 0.031 + 0.6) * 0.5) }
            source.push(left: left, right: right)
            v.source = source
            // The samples arrive in the first settle frame only; keep the trace.
            v.persistence = 1_000_000
            return v
        },
    ]

    /// Decaying tones, deterministic.
    static let waveformSamples: [Float] = (0..<24_000).map { i in
        let t = Double(i % 6000) / 48_000
        let hit = Double(i / 6000)
        return Float(sin(2 * .pi * (110 + 55 * hit) * t) * exp(-t * 18) * 0.9)
    }

    static let menuItems = [
        LumenMenuItem("Duplicate", systemImage: "plus.square.on.square"),
        LumenMenuItem("Rename", systemImage: "pencil"),
        LumenMenuItem("Move to…", systemImage: "folder", isEnabled: false),
        LumenMenuItem("Share", systemImage: "square.and.arrow.up"),
        LumenMenuItem("Delete", systemImage: "trash", isDestructive: true),
    ]

    /// A menu open under a button at (40, 30) in a 600 × 600 window, with
    /// the first item highlighted and "Rename" checked.
    private static func menuFixture(_ style: LumenMenuStyle) -> ControlFixture {
        let items = style == .drum ? (1...16).map { LumenMenuItem("Channel \($0)") } : menuItems
        let placement = LumenMenuView.place(items: items, style: style,
                                            anchor: CGRect(x: 40, y: 30, width: 130, height: 32),
                                            hostSize: CGSize(width: 600, height: 600))
        return ControlFixture(name: "menu-\(style.rawValue)", size: placement.frame.size) {
            let v = prepare(LumenMenuView(frame: .zero))
            v.items = items
            v.apply(placement)
            v.checkedIndex = style == .drum ? 4 : 1
            v.moveHighlight(1)
            v.snapOpen()
            return v
        }
    }

    private static func tooltipFixture() -> ControlFixture {
        let placement = LumenTooltipView.place(text: "Drive amount", anchor: CGRect(x: 60, y: 80, width: 80, height: 30),
                                               hostSize: CGSize(width: 400, height: 300), safeTop: 0)
        return ControlFixture(name: "tooltip", size: placement.frame.size) {
            let v = prepare(LumenTooltipView(frame: .zero))
            v.text = "Drive amount"
            v.apply(placement)
            v.snapShown()
            return v
        }
    }

    /// No countdown, so the render does not depend on time passing.
    private static func toastFixture() -> ControlFixture {
        let toast = LumenToast("Preset saved", kind: .success, duration: 0)
        let placement = LumenToastView.place(toast, hostSize: CGSize(width: 420, height: 300), safeTop: 0)
        return ControlFixture(name: "toast", size: placement.frame.size) {
            let v = prepare(LumenToastView(frame: .zero))
            v.toast = toast
            v.pill = placement.pill
            v.snapShown()
            return v
        }
    }

    private static func curveEditor(_ variant: LumenCurveEditorView.Variant,
                                    configure: @escaping (LumenCurveEditorView) -> Void = { _ in }) -> ControlFixture {
        ControlFixture(name: "curve-\(variant.rawValue)", size: CGSize(width: 300, height: 200)) {
            let v = prepare(LumenCurveEditorView(frame: .zero))
            v.variant = variant
            configure(v)
            return v
        }
    }

    private static func variantSlider(_ variant: LumenVariantSliderView.Variant, value: Double, height: CGFloat = 64,
                                      configure: @escaping (LumenVariantSliderView) -> Void = { _ in }) -> ControlFixture {
        ControlFixture(name: "slider-\(variant.rawValue)", size: CGSize(width: 260, height: height)) {
            let v = prepare(LumenVariantSliderView(frame: .zero))
            v.variant = variant
            configure(v)
            v.setValue(value, notify: false)
            return v
        }
    }

    private static func button(_ variant: LumenButtonView.Variant) -> LumenButtonView {
        let v = prepare(LumenButtonView(frame: .zero))
        v.variant = variant
        v.title = "Continue"
        return v
    }
}
