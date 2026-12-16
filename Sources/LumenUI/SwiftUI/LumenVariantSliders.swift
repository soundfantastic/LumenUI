import SwiftUI

// SwiftUI sliders backed by `LumenVariantSliderView`, one type per shape.
// Each takes exactly the size SwiftUI gives it.

/// A bubble pushing through a tube of liquid.
///
///     LumenLiquidSlider("Level", value: $level)
///         .frame(width: 240, height: 48)
public struct LumenLiquidSlider: View {
    private let configuration: LumenVariantSliderRepresentable.Configuration

    public init(_ title: String, value: Binding<Double>, in range: ClosedRange<Double> = 0...1,
                defaultValue: Double? = nil, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        configuration = .init(variant: .liquid, title: title, value: value, range: range,
                              defaultValue: defaultValue ?? (range.lowerBound + range.upperBound) / 2,
                              onEditingChanged: onEditingChanged)
    }

    public var body: some View { LumenVariantSliderRepresentable(configuration: configuration) }
}

/// A taut string that bends toward the finger and vibrates when let go.
///
///     LumenStringSlider("Tension", value: $tension)
///         .frame(width: 240, height: 64)
public struct LumenStringSlider: View {
    private let configuration: LumenVariantSliderRepresentable.Configuration

    public init(_ title: String, value: Binding<Double>, in range: ClosedRange<Double> = 0...1,
                defaultValue: Double? = nil, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        configuration = .init(variant: .string, title: title, value: value, range: range,
                              defaultValue: defaultValue ?? (range.lowerBound + range.upperBound) / 2,
                              onEditingChanged: onEditingChanged)
    }

    public var body: some View { LumenVariantSliderRepresentable(configuration: configuration) }
}

/// Tick marks under a fixed centre line; drag or flick, it snaps to `step`.
///
///     LumenRulerSlider("Rotation", value: $angle, in: -45...45, step: 0.5,
///                      format: { String(format: "%+.1f°", $0) })
///         .frame(width: 280, height: 64)
public struct LumenRulerSlider: View {
    private let configuration: LumenVariantSliderRepresentable.Configuration

    public init(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>, step: Double,
                defaultValue: Double? = nil, format: @escaping (Double) -> String = { String(format: "%.1f", $0) },
                onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        configuration = .init(variant: .ruler, title: title, value: value, range: range,
                              defaultValue: defaultValue ?? (range.lowerBound + range.upperBound) / 2,
                              step: step, format: format, onEditingChanged: onEditingChanged)
    }

    public var body: some View { LumenVariantSliderRepresentable(configuration: configuration) }
}

/// Discrete labelled stops; the thumb snaps between them.
///
///     LumenSteppedSlider("Quality", selection: $quality, stops: ["Off", "Low", "Mid", "High", "Max"])
///         .frame(width: 280, height: 64)
public struct LumenSteppedSlider: View {
    private let configuration: LumenVariantSliderRepresentable.Configuration

    public init(_ title: String, selection: Binding<Int>, stops: [String], defaultSelection: Int = 0) {
        let value = Binding<Double>(get: { Double(selection.wrappedValue) },
                                    set: { selection.wrappedValue = Int($0.rounded()) })
        configuration = .init(variant: .stepped, title: title, value: value,
                              range: 0...Double(max(stops.count - 1, 1)),
                              defaultValue: Double(defaultSelection), stops: stops)
    }

    public var body: some View { LumenVariantSliderRepresentable(configuration: configuration) }
}

/// A seek bar drawn as a waveform, with a lens while dragging.
///
///     LumenScrubber("Position", value: $seconds, in: 0...duration, waveform: levels,
///                   format: { String(format: "%d:%02d", Int($0) / 60, Int($0) % 60) })
///         .frame(width: 300, height: 56)
public struct LumenScrubber: View {
    private let configuration: LumenVariantSliderRepresentable.Configuration

    public init(_ title: String, value: Binding<Double>, in range: ClosedRange<Double> = 0...1,
                waveform: [Float], format: @escaping (Double) -> String = { String(format: "%.0f", $0) },
                onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        configuration = .init(variant: .scrubber, title: title, value: value, range: range,
                              defaultValue: range.lowerBound, format: format, waveform: waveform,
                              onEditingChanged: onEditingChanged)
    }

    public var body: some View { LumenVariantSliderRepresentable(configuration: configuration) }
}

/// A gradient track whose thumb shows the color under it (default: hue).
///
///     LumenGradientSlider("Hue", value: $hue)
///     LumenGradientSlider("Temperature", value: $kelvin, in: 2000...9000,
///                         colors: [.orange, .white, .cyan])
public struct LumenGradientSlider: View {
    private let title: String
    private let value: Binding<Double>
    private let range: ClosedRange<Double>
    private let colors: [Color]?
    private let onEditingChanged: (Bool) -> Void

    @Environment(\.self) private var environment

    public init(_ title: String, value: Binding<Double>, in range: ClosedRange<Double> = 0...1,
                colors: [Color]? = nil, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self.title = title
        self.value = value
        self.range = range
        self.colors = colors
        self.onEditingChanged = onEditingChanged
    }

    public var body: some View {
        let stops = colors?.map { LumenStyle.rgba($0, in: environment) } ?? LumenVariantSliderView.hueStops
        LumenVariantSliderRepresentable(configuration: .init(
            variant: .gradient, title: title, value: value, range: range,
            defaultValue: (range.lowerBound + range.upperBound) / 2,
            gradient: stops, onEditingChanged: onEditingChanged))
    }
}

/// A slider bent into an arc, with the value in the middle.
///
///     LumenArcSlider("Speed", value: $speed, in: 0...200, unit: "km/h")
///         .frame(width: 220, height: 170)
public struct LumenArcSlider: View {
    private let configuration: LumenVariantSliderRepresentable.Configuration

    public init(_ title: String, value: Binding<Double>, in range: ClosedRange<Double> = 0...1,
                unit: String = "", defaultValue: Double? = nil,
                format: @escaping (Double) -> String = { String(format: "%.0f", $0) },
                onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        configuration = .init(variant: .arc, title: title, value: value, range: range,
                              defaultValue: defaultValue ?? range.lowerBound, format: format, unit: unit,
                              onEditingChanged: onEditingChanged)
    }

    public var body: some View { LumenVariantSliderRepresentable(configuration: configuration) }
}

/// Lights from the centre outward and catches at zero (pan, balance, trim).
///
///     LumenBipolarSlider("Pan", value: $pan, format: { $0 == 0 ? "C" : String(format: $0 < 0 ? "L %.0f" : "R %.0f", abs($0) * 100) })
///         .frame(width: 260, height: 64)
public struct LumenBipolarSlider: View {
    private let configuration: LumenVariantSliderRepresentable.Configuration

    public init(_ title: String, value: Binding<Double>, in range: ClosedRange<Double> = -1...1,
                format: @escaping (Double) -> String = { String(format: "%+.2f", $0) },
                onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        configuration = .init(variant: .bipolar, title: title, value: value, range: range,
                              defaultValue: (range.lowerBound + range.upperBound) / 2, format: format,
                              onEditingChanged: onEditingChanged)
    }

    public var body: some View { LumenVariantSliderRepresentable(configuration: configuration) }
}

/// A row of rising bars that light one by one.
///
///     LumenBarsSlider("Volume", value: $volume, bars: 14)
///         .frame(width: 240, height: 64)
public struct LumenBarsSlider: View {
    private let configuration: LumenVariantSliderRepresentable.Configuration

    public init(_ title: String, value: Binding<Double>, in range: ClosedRange<Double> = 0...1,
                bars: Int = 14, defaultValue: Double? = nil, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        configuration = .init(variant: .bars, title: title, value: value, range: range,
                              defaultValue: defaultValue ?? (range.lowerBound + range.upperBound) / 2,
                              barCount: bars, onEditingChanged: onEditingChanged)
    }

    public var body: some View { LumenVariantSliderRepresentable(configuration: configuration) }
}

// MARK: - Shared representable

@MainActor
struct LumenVariantSliderRepresentable {
    struct Configuration {
        var variant: LumenVariantSliderView.Variant
        var title: String
        var value: Binding<Double>
        var range: ClosedRange<Double>
        var defaultValue: Double
        var step: Double? = nil
        var format: ((Double) -> String)? = nil
        var unit: String = ""
        var stops: [String] = []
        var waveform: [Float] = []
        var gradient: [SIMD4<Float>]? = nil
        var barCount = 14
        var onEditingChanged: (Bool) -> Void = { _ in }
    }

    let configuration: Configuration

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    final class Coordinator {
        var configuration: Configuration
        var waveformCount = -1
        init(configuration: Configuration) { self.configuration = configuration }
    }

    func makeCoordinator() -> Coordinator { Coordinator(configuration: configuration) }

    private func make(_ coordinator: Coordinator) -> LumenVariantSliderView {
        let view = LumenVariantSliderView(frame: .zero)
        view.onValueChange = { coordinator.configuration.value.wrappedValue = $0 }
        view.onEditingChanged = { coordinator.configuration.onEditingChanged($0) }
        update(view, coordinator)
        return view
    }

    private func update(_ view: LumenVariantSliderView, _ coordinator: Coordinator) {
        coordinator.configuration = configuration
        let c = configuration
        if view.variant != c.variant { view.variant = c.variant }
        if view.stops != c.stops { view.stops = c.stops }
        if view.range != c.range { view.range = c.range }
        view.defaultValue = c.defaultValue
        view.step = c.step
        if let format = c.format { view.format = format }
        if view.unit != c.unit { view.unit = c.unit }
        if coordinator.waveformCount != c.waveform.count || view.waveform.first != c.waveform.first {
            coordinator.waveformCount = c.waveform.count
            view.waveform = c.waveform
        }
        if let gradient = c.gradient, view.gradient != gradient { view.gradient = gradient }
        if view.barCount != c.barCount { view.barCount = c.barCount }
        if !view.isDragging, view.value != c.value.wrappedValue {
            view.setValue(c.value.wrappedValue, notify: false)
        }
        #if canImport(UIKit)
        view.accessibilityLabel = c.title
        #else
        view.setAccessibilityLabel(c.title)
        #endif
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion
    }
}

#if canImport(UIKit)
extension LumenVariantSliderRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenVariantSliderView { make(context.coordinator) }
    func updateUIView(_ uiView: LumenVariantSliderView, context: Context) { update(uiView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LumenVariantSliderView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 260, height: proposal.height ?? uiView.intrinsicContentSize.height)
    }
}
#elseif canImport(AppKit)
extension LumenVariantSliderRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenVariantSliderView { make(context.coordinator) }
    func updateNSView(_ nsView: LumenVariantSliderView, context: Context) { update(nsView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LumenVariantSliderView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 260, height: proposal.height ?? nsView.intrinsicContentSize.height)
    }
}
#endif
