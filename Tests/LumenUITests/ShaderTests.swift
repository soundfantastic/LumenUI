import XCTest
import Metal
import LumenUIShaderTypes
@testable import LumenUI

/// Checks the shader library against the Swift side: every fragment a style
/// names exists and links, and every struct Swift passes has the size Metal
/// expects. A mismatch here means garbage uniforms, not a crash.
@MainActor
final class ShaderTests: XCTestCase {

    private var styleFragments: [String] {
        let s = LumenStyle.default
        return [s.knobFragment, s.sliderFragment, s.verticalSliderFragment, s.toggleFragment,
                s.stompFragment, s.xyPadFragment, s.wheelFragment, s.envelopeFragment,
                s.scopeFragment, s.meterFragment, s.progressFragment, s.segmentedFragment,
                s.rangeSliderFragment, s.colorWheelFragment, s.gaugeFragment,
                s.radialMenuFragment, s.tabBarFragment, s.textFieldFragment, s.stepperFragment, s.popupButtonFragment, s.tooltipFragment, s.toastFragment, s.listRowFragment, s.pianoFragment, s.eqFragment,
                s.sequencerFragment, s.fretboardFragment, s.tunerFragment, s.padGridFragment,
                s.waveformFragment, s.vectorscopeFragment, s.slideButtonFragment,
                s.actionButtonFragment, s.transportFragment, s.curveEditorFragment]
            + LumenMenuStyle.allCases.map { "\(s.menuFragmentPrefix)_\($0.rawValue)_fragment" }
            + LumenVariantSliderView.Variant.allCases.map { "\(s.variantSliderFragmentPrefix)_\($0.rawValue)_fragment" }
    }

    private var buttonFragments: [String] {
        let prefix = LumenStyle.default.buttonFragmentPrefix
        let variants: [LumenButtonView.Variant] = [.ripple, .aurora, .jelly, .holdToConfirm, .burst, .keycap,
                                                   .magnetic, .neon, .arcade, .cooldown, .dissolve]
        return variants.map { "\(prefix)_\($0.rawValue)_fragment" }
    }

    /// Size of the struct each fragment expects at buffer(1), when it has one.
    private let infoSizes: [String: Int] = [
        "lumen_knob_fragment": MemoryLayout<LULabelInfo>.stride,
        "lumen_xypad_fragment": MemoryLayout<LUXYPadInfo>.stride,
        "lumen_envelope_fragment": MemoryLayout<LUEnvelopeInfo>.stride,
        "lumen_scope_fragment": MemoryLayout<LUScopeInfo>.stride,
        "lumen_meter_fragment": MemoryLayout<LUMeterInfo>.stride,
        "lumen_progress_fragment": MemoryLayout<LUProgressInfo>.stride,
        "lumen_segmented_fragment": MemoryLayout<LUSegmentedInfo>.stride,
        "lumen_range_slider_fragment": MemoryLayout<LURangeSliderInfo>.stride,
        "lumen_color_wheel_fragment": MemoryLayout<LUColorWheelInfo>.stride,
        "lumen_gauge_fragment": MemoryLayout<LUGaugeInfo>.stride,
        "lumen_radial_menu_fragment": MemoryLayout<LURadialMenuInfo>.stride,
        "lumen_tab_bar_fragment": MemoryLayout<LUTabBarInfo>.stride,
        "lumen_text_field_fragment": MemoryLayout<LUTextFieldInfo>.stride,
        "lumen_stepper_fragment": MemoryLayout<LUStepperInfo>.stride,
        "lumen_popup_button_fragment": MemoryLayout<LUPopupButtonInfo>.stride,
        "lumen_tooltip_fragment": MemoryLayout<LUTooltipInfo>.stride,
        "lumen_toast_fragment": MemoryLayout<LUToastInfo>.stride,
        "lumen_list_row_fragment": MemoryLayout<LUListRowInfo>.stride,
        "lumen_piano_fragment": MemoryLayout<LUPianoInfo>.stride,
        "lumen_eq_fragment": MemoryLayout<LUEQInfo>.stride,
        "lumen_sequencer_fragment": MemoryLayout<LUSequencerInfo>.stride,
        "lumen_fretboard_fragment": MemoryLayout<LUFretboardInfo>.stride,
        "lumen_tuner_fragment": MemoryLayout<LUTunerInfo>.stride,
        "lumen_pad_grid_fragment": MemoryLayout<LUPadGridInfo>.stride,
        "lumen_waveform_fragment": MemoryLayout<LUWaveformInfo>.stride,
        "lumen_vectorscope_fragment": MemoryLayout<LUVectorscopeInfo>.stride,
        "lumen_menu_liquid_fragment": MemoryLayout<LUMenuInfo>.stride,
        "lumen_menu_spotlight_fragment": MemoryLayout<LUMenuInfo>.stride,
        "lumen_menu_fan_fragment": MemoryLayout<LUMenuInfo>.stride,
        "lumen_menu_unfold_fragment": MemoryLayout<LUMenuInfo>.stride,
        "lumen_menu_drum_fragment": MemoryLayout<LUMenuInfo>.stride,
        "lumen_button_ripple_fragment": MemoryLayout<LUButtonInfo>.stride,
        "lumen_button_aurora_fragment": MemoryLayout<LUButtonInfo>.stride,
        "lumen_button_jelly_fragment": MemoryLayout<LUButtonInfo>.stride,
        "lumen_button_hold_fragment": MemoryLayout<LUButtonInfo>.stride,
        "lumen_button_burst_fragment": MemoryLayout<LUButtonInfo>.stride,
        "lumen_button_keycap_fragment": MemoryLayout<LUButtonInfo>.stride,
        "lumen_button_magnetic_fragment": MemoryLayout<LUButtonInfo>.stride,
        "lumen_button_neon_fragment": MemoryLayout<LUButtonInfo>.stride,
        "lumen_button_arcade_fragment": MemoryLayout<LUButtonInfo>.stride,
        "lumen_button_cooldown_fragment": MemoryLayout<LUButtonInfo>.stride,
        "lumen_button_dissolve_fragment": MemoryLayout<LUButtonInfo>.stride,
        "lumen_slide_button_fragment": MemoryLayout<LUSlideInfo>.stride,
        "lumen_action_button_fragment": MemoryLayout<LUActionButtonInfo>.stride,
        "lumen_transport_fragment": MemoryLayout<LUTransportInfo>.stride,
        "lumen_vslider_liquid_fragment": MemoryLayout<LUVariantSliderInfo>.stride,
        "lumen_curve_editor_fragment": MemoryLayout<LUCurveEditorInfo>.stride,
        "lumen_vslider_string_fragment": MemoryLayout<LUVariantSliderInfo>.stride,
        "lumen_vslider_ruler_fragment": MemoryLayout<LUVariantSliderInfo>.stride,
        "lumen_vslider_stepped_fragment": MemoryLayout<LUVariantSliderInfo>.stride,
        "lumen_vslider_scrubber_fragment": MemoryLayout<LUVariantSliderInfo>.stride,
        "lumen_vslider_gradient_fragment": MemoryLayout<LUVariantSliderInfo>.stride,
        "lumen_vslider_arc_fragment": MemoryLayout<LUVariantSliderInfo>.stride,
        "lumen_vslider_bipolar_fragment": MemoryLayout<LUVariantSliderInfo>.stride,
        "lumen_vslider_bars_fragment": MemoryLayout<LUVariantSliderInfo>.stride,
    ]

    func testEveryStyleFragmentExists() throws {
        try requireMetal()
        let names = Set(LumenRenderer.shared.functionNames)
        XCTAssertTrue(names.contains("lumen_fullscreen_vertex"))
        for name in styleFragments + buttonFragments {
            XCTAssertTrue(names.contains(name), "Missing fragment function \(name)")
        }
    }

    func testEveryFragmentBuildsAPipeline() throws {
        try requireMetal()
        let fragments = LumenRenderer.shared.functionNames.filter { $0.hasSuffix("_fragment") }
        XCTAssertGreaterThanOrEqual(fragments.count, styleFragments.count + buttonFragments.count)
        for name in fragments {
            XCTAssertNoThrow(try LumenRenderer.shared.pipeline(fragment: name, pixelFormat: .bgra8Unorm),
                             "Pipeline for \(name) failed")
        }
    }

    func testStructSizesMatchMetal() throws {
        try requireMetal()
        let renderer = LumenRenderer.shared
        let uniformSize = MemoryLayout<LUControlUniforms>.stride
        guard let vertex = renderer.function(named: "lumen_fullscreen_vertex") else {
            return XCTFail("Missing vertex function")
        }

        for name in styleFragments + buttonFragments {
            guard let fragment = renderer.function(named: name) else {
                XCTFail("Missing fragment function \(name)")
                continue
            }
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = vertex
            descriptor.fragmentFunction = fragment
            descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm

            let (_, reflection) = try renderer.device.makeRenderPipelineState(descriptor: descriptor,
                                                                              options: [.bindingInfo])
            let buffers = (reflection?.fragmentBindings ?? []).compactMap { $0 as? MTLBufferBinding }
            let sizes = Dictionary(buffers.map { ($0.index, $0.bufferDataSize) }, uniquingKeysWith: { a, _ in a })

            XCTAssertEqual(sizes[0], uniformSize,
                           "\(name): LUControlUniforms is \(uniformSize) bytes in Swift, \(sizes[0] ?? -1) in Metal")
            if let expected = infoSizes[name] {
                XCTAssertEqual(sizes[1], expected,
                               "\(name): info struct is \(expected) bytes in Swift, \(sizes[1] ?? -1) in Metal")
            }
        }
    }

    func testUnknownFragmentFailsCleanly() throws {
        try requireMetal()
        XCTAssertThrowsError(try LumenRenderer.shared.pipeline(fragment: "no_such_fragment", pixelFormat: .bgra8Unorm))
    }
}
