import SwiftUI

/// SwiftUI slider backed by `LumenSliderView`.
///
///     LumenSlider("Volume", value: $volume)
///         .lumenStyle(.neon)
///
///     LumenSlider("Fader", value: $fader, axis: .vertical)
///         .frame(height: 200)
public struct LumenSlider: View {
    @Binding private var value: Double
    private let label: String
    private let range: ClosedRange<Double>
    private let defaultValue: Double?
    private let steps: Int?
    private let axis: Axis
    private let thickness: CGFloat
    private let onEditingChanged: (Bool) -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ label: String = "Slider",
                value: Binding<Double>,
                in range: ClosedRange<Double> = 0...1,
                defaultValue: Double? = nil,
                steps: Int? = nil,
                axis: Axis = .horizontal,
                thickness: CGFloat = 32,
                onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self._value = value
        self.label = label
        self.range = range
        self.defaultValue = defaultValue
        self.steps = steps
        self.axis = axis
        self.thickness = thickness
        self.onEditingChanged = onEditingChanged
    }

    public var body: some View {
        let slider = LumenSliderRepresentable(value: $value,
                                              label: label,
                                              range: range,
                                              defaultValue: defaultValue,
                                              steps: steps,
                                              axis: axis == .vertical ? .vertical : .horizontal,
                                              style: style,
                                              isEnabled: isEnabled,
                                              reduceMotion: reduceMotion,
                                              onEditingChanged: onEditingChanged)
        if axis == .vertical {
            slider.frame(width: thickness)
        } else {
            slider.frame(height: thickness)
        }
    }
}

@MainActor
struct LumenSliderRepresentable {
    @Binding var value: Double
    let label: String
    let range: ClosedRange<Double>
    let defaultValue: Double?
    let steps: Int?
    let axis: LumenSliderView.Axis
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool
    let onEditingChanged: (Bool) -> Void

    final class Coordinator {
        var value: Binding<Double>
        var onEditingChanged: (Bool) -> Void

        init(value: Binding<Double>, onEditingChanged: @escaping (Bool) -> Void) {
            self.value = value
            self.onEditingChanged = onEditingChanged
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(value: $value, onEditingChanged: onEditingChanged)
    }

    private func makeSlider(coordinator: Coordinator) -> LumenSliderView {
        let view = LumenSliderView(frame: .zero)
        view.onValueChange = { coordinator.value.wrappedValue = $0 }
        view.onEditingChanged = { coordinator.onEditingChanged($0) }
        updateSlider(view, coordinator: coordinator)
        return view
    }

    private func updateSlider(_ view: LumenSliderView, coordinator: Coordinator) {
        coordinator.value = $value
        coordinator.onEditingChanged = onEditingChanged

        view.label = label
        view.axis = axis
        view.range = range
        view.steps = steps
        view.defaultValue = defaultValue
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion

        if !view.isTracking && view.value != value {
            view.value = value
        }
    }
}

#if canImport(UIKit)
extension LumenSliderRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenSliderView {
        makeSlider(coordinator: context.coordinator)
    }

    func updateUIView(_ uiView: LumenSliderView, context: Context) {
        updateSlider(uiView, coordinator: context.coordinator)
    }
}
#elseif canImport(AppKit)
extension LumenSliderRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenSliderView {
        makeSlider(coordinator: context.coordinator)
    }

    func updateNSView(_ nsView: LumenSliderView, context: Context) {
        updateSlider(nsView, coordinator: context.coordinator)
    }
}
#endif
