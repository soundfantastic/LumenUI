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
    ]

    private static func button(_ variant: LumenButtonView.Variant) -> LumenButtonView {
        let v = prepare(LumenButtonView(frame: .zero))
        v.variant = variant
        v.title = "Continue"
        return v
    }
}
