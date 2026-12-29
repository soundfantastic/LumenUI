import SwiftUI
import simd

/// Colors (sRGB, straight alpha) and shader names used by Lumen controls.
public struct LumenStyle: Equatable, Sendable {
    public var accent: SIMD4<Float>
    public var track: SIMD4<Float>
    public var body: SIMD4<Float>
    public var knobFragment: String
    public var sliderFragment: String
    public var verticalSliderFragment: String
    public var toggleFragment: String
    public var stompFragment: String
    public var xyPadFragment: String
    public var wheelFragment: String
    public var envelopeFragment: String
    public var scopeFragment: String
    public var meterFragment: String
    public var progressFragment: String
    public var segmentedFragment: String
    public var rangeSliderFragment: String
    public var colorWheelFragment: String
    public var gaugeFragment: String
    public var radialMenuFragment: String
    public var tabBarFragment: String

    /// Text and idle icons drawn on the control's own surfaces.
    public var labelColor = SIMD4<Float>(0.86, 0.87, 0.90, 1)

    /// Level meter warning zone (sRGB, straight alpha).
    public var warningColor = SIMD4<Float>(1.00, 0.74, 0.22, 1)
    /// Level meter clip zone and clip light; fill of hold-to-confirm buttons.
    public var clipColor = SIMD4<Float>(1.00, 0.27, 0.23, 1)

    /// Button shaders are named "<prefix>_<variant>_fragment", e.g.
    /// "lumen_button_ripple_fragment". Point this at your own set to restyle all buttons.
    public var buttonFragmentPrefix = "lumen_button"

    public var textFieldFragment = "lumen_text_field_fragment"
    public var stepperFragment = "lumen_stepper_fragment"
    public var popupButtonFragment = "lumen_popup_button_fragment"
    public var tooltipFragment = "lumen_tooltip_fragment"
    public var toastFragment = "lumen_toast_fragment"
    public var listRowFragment = "lumen_list_row_fragment"
    public var pianoFragment = "lumen_piano_fragment"
    public var eqFragment = "lumen_eq_fragment"
    public var sequencerFragment = "lumen_sequencer_fragment"
    public var fretboardFragment = "lumen_fretboard_fragment"
    public var tunerFragment = "lumen_tuner_fragment"
    public var padGridFragment = "lumen_pad_grid_fragment"
    public var waveformFragment = "lumen_waveform_fragment"
    public var vectorscopeFragment = "lumen_vectorscope_fragment"
    public var slideButtonFragment = "lumen_slide_button_fragment"
    public var actionButtonFragment = "lumen_action_button_fragment"
    public var transportFragment = "lumen_transport_fragment"
    /// Slider variants are drawn by "<prefix>_<variant>_fragment", e.g. "lumen_vslider_liquid_fragment".
    public var variantSliderFragmentPrefix = "lumen_vslider"
    public var curveEditorFragment = "lumen_curve_editor_fragment"

    /// Success toasts.
    public var successColor = SIMD4<Float>(0.30, 0.85, 0.52, 1)

    /// Popup menus are drawn by "<prefix>_<look>_fragment", e.g.
    /// "lumen_menu_liquid_fragment".
    public var menuFragmentPrefix = "lumen_menu"

    public init(accent: SIMD4<Float>,
                track: SIMD4<Float>,
                body: SIMD4<Float>,
                knobFragment: String = "lumen_knob_fragment",
                sliderFragment: String = "lumen_slider_fragment",
                verticalSliderFragment: String = "lumen_slider_vertical_fragment",
                toggleFragment: String = "lumen_toggle_fragment",
                stompFragment: String = "lumen_stomp_fragment",
                xyPadFragment: String = "lumen_xypad_fragment",
                wheelFragment: String = "lumen_wheel_fragment",
                envelopeFragment: String = "lumen_envelope_fragment",
                scopeFragment: String = "lumen_scope_fragment",
                meterFragment: String = "lumen_meter_fragment",
                progressFragment: String = "lumen_progress_fragment",
                segmentedFragment: String = "lumen_segmented_fragment",
                rangeSliderFragment: String = "lumen_range_slider_fragment",
                colorWheelFragment: String = "lumen_color_wheel_fragment",
                gaugeFragment: String = "lumen_gauge_fragment",
                radialMenuFragment: String = "lumen_radial_menu_fragment",
                tabBarFragment: String = "lumen_tab_bar_fragment") {
        self.accent = accent
        self.track = track
        self.body = body
        self.knobFragment = knobFragment
        self.sliderFragment = sliderFragment
        self.verticalSliderFragment = verticalSliderFragment
        self.toggleFragment = toggleFragment
        self.stompFragment = stompFragment
        self.xyPadFragment = xyPadFragment
        self.wheelFragment = wheelFragment
        self.envelopeFragment = envelopeFragment
        self.scopeFragment = scopeFragment
        self.meterFragment = meterFragment
        self.progressFragment = progressFragment
        self.segmentedFragment = segmentedFragment
        self.rangeSliderFragment = rangeSliderFragment
        self.colorWheelFragment = colorWheelFragment
        self.gaugeFragment = gaugeFragment
        self.radialMenuFragment = radialMenuFragment
        self.tabBarFragment = tabBarFragment
    }

    public init(accent: Color,
                track: Color,
                body: Color,
                knobFragment: String = "lumen_knob_fragment",
                sliderFragment: String = "lumen_slider_fragment",
                verticalSliderFragment: String = "lumen_slider_vertical_fragment",
                toggleFragment: String = "lumen_toggle_fragment",
                stompFragment: String = "lumen_stomp_fragment",
                xyPadFragment: String = "lumen_xypad_fragment",
                wheelFragment: String = "lumen_wheel_fragment",
                envelopeFragment: String = "lumen_envelope_fragment",
                scopeFragment: String = "lumen_scope_fragment",
                meterFragment: String = "lumen_meter_fragment",
                progressFragment: String = "lumen_progress_fragment",
                segmentedFragment: String = "lumen_segmented_fragment",
                rangeSliderFragment: String = "lumen_range_slider_fragment",
                colorWheelFragment: String = "lumen_color_wheel_fragment",
                gaugeFragment: String = "lumen_gauge_fragment",
                radialMenuFragment: String = "lumen_radial_menu_fragment",
                tabBarFragment: String = "lumen_tab_bar_fragment") {
        self.init(accent: Self.rgba(accent),
                  track: Self.rgba(track),
                  body: Self.rgba(body),
                  knobFragment: knobFragment,
                  sliderFragment: sliderFragment,
                  verticalSliderFragment: verticalSliderFragment,
                  toggleFragment: toggleFragment,
                  stompFragment: stompFragment,
                  xyPadFragment: xyPadFragment,
                  wheelFragment: wheelFragment,
                  envelopeFragment: envelopeFragment,
                  scopeFragment: scopeFragment,
                  meterFragment: meterFragment,
                  progressFragment: progressFragment,
                  segmentedFragment: segmentedFragment,
                  rangeSliderFragment: rangeSliderFragment,
                  colorWheelFragment: colorWheelFragment,
                  gaugeFragment: gaugeFragment,
                  radialMenuFragment: radialMenuFragment,
                  tabBarFragment: tabBarFragment)
    }

    static func rgba(_ color: Color, in environment: EnvironmentValues = EnvironmentValues()) -> SIMD4<Float> {
        let resolved = color.resolve(in: environment)
        return SIMD4<Float>(resolved.red, resolved.green, resolved.blue, resolved.opacity)
    }

    /// The style used when none is set: `.default` in dark mode, `.light` in
    /// light mode, with the app's accent color (the AccentColor asset, or
    /// system blue) as the accent.
    public static func automatic(for environment: EnvironmentValues) -> LumenStyle {
        var style = environment.colorScheme == .light ? LumenStyle.light : LumenStyle.default
        style.accent = rgba(Color.accentColor, in: environment)
        return style
    }

    static func preset(isDark: Bool) -> LumenStyle { isDark ? .default : .light }

    /// Returns a copy with a different accent, keeping everything else.
    public func accent(_ color: Color) -> LumenStyle {
        var style = self
        style.accent = Self.rgba(color)
        return style
    }
}

public extension LumenStyle {
    static let `default` = LumenStyle(
        accent: SIMD4<Float>(0.33, 0.67, 1.00, 1.0),
        track: SIMD4<Float>(1.00, 1.00, 1.00, 0.12),
        body: SIMD4<Float>(0.20, 0.21, 0.24, 1.0)
    )

    static let neon = LumenStyle(
        accent: SIMD4<Float>(0.20, 1.00, 0.75, 1.0),
        track: SIMD4<Float>(0.20, 1.00, 0.75, 0.12),
        body: SIMD4<Float>(0.08, 0.09, 0.11, 1.0)
    )

    static let ember = LumenStyle(
        accent: SIMD4<Float>(1.00, 0.45, 0.15, 1.0),
        track: SIMD4<Float>(1.00, 1.00, 1.00, 0.10),
        body: SIMD4<Float>(0.17, 0.13, 0.12, 1.0)
    )

    /// For light backgrounds: light gray surfaces, dark text, darker tracks.
    static let light: LumenStyle = {
        var style = LumenStyle(
            accent: SIMD4<Float>(0.10, 0.48, 1.00, 1.0),
            track: SIMD4<Float>(0.00, 0.00, 0.00, 0.13),
            body: SIMD4<Float>(0.80, 0.81, 0.84, 1.0)
        )
        style.labelColor = SIMD4<Float>(0.14, 0.15, 0.17, 1)
        return style
    }()
}

// MARK: - SwiftUI environment

private struct LumenStyleKey: EnvironmentKey {
    static let defaultValue: LumenStyle? = nil
}

public extension EnvironmentValues {
    /// The style set with `.lumenStyle(_:)`, or `LumenStyle.automatic(for:)`
    /// (app accent color, light or dark variant) when none is set.
    var lumenStyle: LumenStyle {
        get { self[LumenStyleKey.self] ?? LumenStyle.automatic(for: self) }
        set { self[LumenStyleKey.self] = newValue }
    }
}

public extension View {
    func lumenStyle(_ style: LumenStyle) -> some View {
        environment(\.lumenStyle, style)
    }
}
