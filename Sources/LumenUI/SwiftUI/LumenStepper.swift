import SwiftUI

/// SwiftUI stepper backed by `LumenStepperView`.
///
///     LumenStepper("Quantity", value: $quantity, in: 1...99)
///         .frame(width: 128, height: 40)
///
///     LumenStepper("Tempo", value: $bpm, in: 40...240, step: 0.5,
///                  format: { String(format: "%.1f BPM", $0) })
public struct LumenStepper: View {
    @Binding private var value: Double
    private let label: String
    private let range: ClosedRange<Double>
    private let step: Double
    private let format: ((Double) -> String)?
    private let onEditingChanged: (Bool) -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ label: String = "Stepper",
                value: Binding<Double>,
                in range: ClosedRange<Double> = 0...10,
                step: Double = 1,
                format: ((Double) -> String)? = nil,
                onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self._value = value
        self.label = label
        self.range = range
        self.step = step
        self.format = format
        self.onEditingChanged = onEditingChanged
    }

    public var body: some View {
        LumenStepperRepresentable(value: $value,
                                  label: label,
                                  range: range,
                                  step: step,
                                  format: format,
                                  onEditingChanged: onEditingChanged,
                                  style: style,
                                  isEnabled: isEnabled,
                                  reduceMotion: reduceMotion)
    }
}

@MainActor
struct LumenStepperRepresentable {
    @Binding var value: Double
    let label: String
    let range: ClosedRange<Double>
    let step: Double
    let format: ((Double) -> String)?
    let onEditingChanged: (Bool) -> Void
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool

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

    private func makeStepper(coordinator: Coordinator) -> LumenStepperView {
        let view = LumenStepperView(frame: .zero)
        view.onValueChange = { coordinator.value.wrappedValue = $0 }
        view.onEditingChanged = { coordinator.onEditingChanged($0) }
        updateStepper(view, coordinator: coordinator)
        return view
    }

    private func updateStepper(_ view: LumenStepperView, coordinator: Coordinator) {
        coordinator.value = $value
        coordinator.onEditingChanged = onEditingChanged

        view.label = label
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion
        view.step = step
        if view.range != range { view.range = range }
        // Closures can't be compared; the formatter is cheap to set every update.
        view.formatter = format
        if view.value != value { view.value = value }
    }
}

#if canImport(UIKit)
extension LumenStepperRepresentable: UIViewRepresentable {
    /// Takes the size SwiftUI offers, so the control never draws outside its frame.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LumenStepperView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? uiView.intrinsicContentSize.width, height: proposal.height ?? uiView.intrinsicContentSize.height)
    }

    func makeUIView(context: Context) -> LumenStepperView {
        makeStepper(coordinator: context.coordinator)
    }

    func updateUIView(_ uiView: LumenStepperView, context: Context) {
        updateStepper(uiView, coordinator: context.coordinator)
    }
}
#elseif canImport(AppKit)
extension LumenStepperRepresentable: NSViewRepresentable {
    /// Takes the size SwiftUI offers, so the control never draws outside its frame.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LumenStepperView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? nsView.intrinsicContentSize.width, height: proposal.height ?? nsView.intrinsicContentSize.height)
    }

    func makeNSView(context: Context) -> LumenStepperView {
        makeStepper(coordinator: context.coordinator)
    }

    func updateNSView(_ nsView: LumenStepperView, context: Context) {
        updateStepper(nsView, coordinator: context.coordinator)
    }
}
#endif
