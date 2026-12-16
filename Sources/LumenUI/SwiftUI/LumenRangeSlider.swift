import SwiftUI

/// SwiftUI two-thumb range slider backed by `LumenRangeSliderView`.
///
///     @State var low = 120.0
///     @State var high = 380.0
///
///     LumenRangeSlider("Price", lower: $low, upper: $high, in: 0...500,
///                      minimumDistance: 20, format: { "€\(Int($0))" })
///         .frame(width: 300, height: 56)
public struct LumenRangeSlider: View {
    @Binding private var lower: Double
    @Binding private var upper: Double
    private let label: String
    private let range: ClosedRange<Double>
    private let steps: Int?
    private let minimumDistance: Double
    private let defaultLower: Double?
    private let defaultUpper: Double?
    private let showsValueLabels: Bool
    private let format: ((Double) -> String)?
    private let onEditingChanged: (Bool) -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ label: String = "Range",
                lower: Binding<Double>,
                upper: Binding<Double>,
                in range: ClosedRange<Double> = 0...1,
                steps: Int? = nil,
                minimumDistance: Double = 0,
                defaultLower: Double? = nil,
                defaultUpper: Double? = nil,
                showsValueLabels: Bool = true,
                format: ((Double) -> String)? = nil,
                onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self._lower = lower
        self._upper = upper
        self.label = label
        self.range = range
        self.steps = steps
        self.minimumDistance = minimumDistance
        self.defaultLower = defaultLower
        self.defaultUpper = defaultUpper
        self.showsValueLabels = showsValueLabels
        self.format = format
        self.onEditingChanged = onEditingChanged
    }

    public var body: some View {
        LumenRangeSliderRepresentable(lower: $lower,
                                      upper: $upper,
                                      label: label,
                                      range: range,
                                      steps: steps,
                                      minimumDistance: minimumDistance,
                                      defaultLower: defaultLower,
                                      defaultUpper: defaultUpper,
                                      showsValueLabels: showsValueLabels,
                                      format: format,
                                      style: style,
                                      isEnabled: isEnabled,
                                      reduceMotion: reduceMotion,
                                      onEditingChanged: onEditingChanged)
    }
}

@MainActor
struct LumenRangeSliderRepresentable {
    @Binding var lower: Double
    @Binding var upper: Double
    let label: String
    let range: ClosedRange<Double>
    let steps: Int?
    let minimumDistance: Double
    let defaultLower: Double?
    let defaultUpper: Double?
    let showsValueLabels: Bool
    let format: ((Double) -> String)?
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool
    let onEditingChanged: (Bool) -> Void

    final class Coordinator {
        var lower: Binding<Double>
        var upper: Binding<Double>
        var onEditingChanged: (Bool) -> Void

        init(lower: Binding<Double>, upper: Binding<Double>, onEditingChanged: @escaping (Bool) -> Void) {
            self.lower = lower
            self.upper = upper
            self.onEditingChanged = onEditingChanged
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(lower: $lower, upper: $upper, onEditingChanged: onEditingChanged)
    }

    private func makeSlider(coordinator: Coordinator) -> LumenRangeSliderView {
        let view = LumenRangeSliderView(frame: .zero)
        view.onValueChange = { newLower, newUpper in
            coordinator.lower.wrappedValue = newLower
            coordinator.upper.wrappedValue = newUpper
        }
        view.onEditingChanged = { coordinator.onEditingChanged($0) }
        updateSlider(view, coordinator: coordinator)
        return view
    }

    private func updateSlider(_ view: LumenRangeSliderView, coordinator: Coordinator) {
        coordinator.lower = $lower
        coordinator.upper = $upper
        coordinator.onEditingChanged = onEditingChanged

        view.label = label
        view.range = range
        view.steps = steps
        view.minimumDistance = minimumDistance
        view.defaultLower = defaultLower
        view.defaultUpper = defaultUpper
        view.showsValueLabels = showsValueLabels
        view.valueFormatter = format
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion

        if !view.isTracking && (view.lowerValue != lower || view.upperValue != upper) {
            view.setValues(lower: lower, upper: upper)
        }
    }
}

#if canImport(UIKit)
extension LumenRangeSliderRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenRangeSliderView {
        makeSlider(coordinator: context.coordinator)
    }

    func updateUIView(_ uiView: LumenRangeSliderView, context: Context) {
        updateSlider(uiView, coordinator: context.coordinator)
    }
}
#elseif canImport(AppKit)
extension LumenRangeSliderRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenRangeSliderView {
        makeSlider(coordinator: context.coordinator)
    }

    func updateNSView(_ nsView: LumenRangeSliderView, context: Context) {
        updateSlider(nsView, coordinator: context.coordinator)
    }
}
#endif
