import SwiftUI

/// SwiftUI knob backed by `LumenKnobView`.
///
///     LumenKnob("Gain", value: $gain, defaultValue: 0.5)
///         .frame(width: 96, height: 96)
///         .lumenStyle(.neon)
public struct LumenKnob: View {
    @Binding private var value: Double
    private let label: String
    private let range: ClosedRange<Double>
    private let defaultValue: Double?
    private let steps: Int?
    private let labels: LumenKnobLabels
    private let onEditingChanged: (Bool) -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ label: String = "Knob",
                value: Binding<Double>,
                in range: ClosedRange<Double> = 0...1,
                defaultValue: Double? = nil,
                steps: Int? = nil,
                labels: LumenKnobLabels = .none,
                onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self._value = value
        self.label = label
        self.range = range
        self.defaultValue = defaultValue
        self.steps = steps
        self.labels = labels
        self.onEditingChanged = onEditingChanged
    }

    public var body: some View {
        LumenKnobRepresentable(value: $value,
                               label: label,
                               range: range,
                               defaultValue: defaultValue,
                               steps: steps,
                               labels: labels,
                               style: style,
                               isEnabled: isEnabled,
                               reduceMotion: reduceMotion,
                               onEditingChanged: onEditingChanged)
            .aspectRatio(1, contentMode: .fit)
    }
}

@MainActor
struct LumenKnobRepresentable {
    @Binding var value: Double
    let label: String
    let range: ClosedRange<Double>
    let defaultValue: Double?
    let steps: Int?
    let labels: LumenKnobLabels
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

    private func makeKnob(coordinator: Coordinator) -> LumenKnobView {
        let view = LumenKnobView(frame: .zero)
        view.onValueChange = { coordinator.value.wrappedValue = $0 }
        view.onEditingChanged = { coordinator.onEditingChanged($0) }
        updateKnob(view, coordinator: coordinator)
        return view
    }

    private func updateKnob(_ view: LumenKnobView, coordinator: Coordinator) {
        coordinator.value = $value
        coordinator.onEditingChanged = onEditingChanged

        view.label = label
        view.range = range
        view.steps = steps
        view.labels = labels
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
extension LumenKnobRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenKnobView {
        makeKnob(coordinator: context.coordinator)
    }

    func updateUIView(_ uiView: LumenKnobView, context: Context) {
        updateKnob(uiView, coordinator: context.coordinator)
    }
}
#elseif canImport(AppKit)
extension LumenKnobRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenKnobView {
        makeKnob(coordinator: context.coordinator)
    }

    func updateNSView(_ nsView: LumenKnobView, context: Context) {
        updateKnob(nsView, coordinator: context.coordinator)
    }
}
#endif
