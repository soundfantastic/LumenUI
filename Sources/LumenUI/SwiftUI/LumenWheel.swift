import SwiftUI

/// SwiftUI pitch / mod wheel backed by `LumenWheelView`.
///
///     LumenWheel("Pitch", value: $bend, mode: .pitchBend)   // -1...1, springs to 0
///         .frame(height: 160)
///
///     LumenWheel("Mod", value: $mod)                        // 0...1, stays put
///         .frame(height: 160)
public struct LumenWheel: View {
    public typealias Mode = LumenWheelView.Mode

    @Binding private var value: Double
    private let label: String
    private let mode: Mode
    private let range: ClosedRange<Double>
    private let defaultValue: Double?
    private let onEditingChanged: (Bool) -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `range` defaults to -1...1 for `.pitchBend` and 0...1 for `.modulation`.
    public init(_ label: String = "Wheel",
                value: Binding<Double>,
                mode: Mode = .modulation,
                in range: ClosedRange<Double>? = nil,
                defaultValue: Double? = nil,
                onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self._value = value
        self.label = label
        self.mode = mode
        self.range = range ?? (mode == .pitchBend ? -1...1 : 0...1)
        self.defaultValue = defaultValue
        self.onEditingChanged = onEditingChanged
    }

    public var body: some View {
        LumenWheelRepresentable(value: $value,
                                label: label,
                                mode: mode,
                                range: range,
                                defaultValue: defaultValue,
                                style: style,
                                isEnabled: isEnabled,
                                reduceMotion: reduceMotion,
                                onEditingChanged: onEditingChanged)
            .aspectRatio(0.36, contentMode: .fit)
    }
}

@MainActor
struct LumenWheelRepresentable {
    @Binding var value: Double
    let label: String
    let mode: LumenWheelView.Mode
    let range: ClosedRange<Double>
    let defaultValue: Double?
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

    private func makeWheel(coordinator: Coordinator) -> LumenWheelView {
        let view = LumenWheelView(frame: .zero)
        view.onValueChange = { coordinator.value.wrappedValue = $0 }
        view.onEditingChanged = { coordinator.onEditingChanged($0) }
        updateWheel(view, coordinator: coordinator)
        return view
    }

    private func updateWheel(_ view: LumenWheelView, coordinator: Coordinator) {
        coordinator.value = $value
        coordinator.onEditingChanged = onEditingChanged

        view.label = label
        view.mode = mode
        view.range = range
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
extension LumenWheelRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenWheelView {
        makeWheel(coordinator: context.coordinator)
    }

    func updateUIView(_ uiView: LumenWheelView, context: Context) {
        updateWheel(uiView, coordinator: context.coordinator)
    }
}
#elseif canImport(AppKit)
extension LumenWheelRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenWheelView {
        makeWheel(coordinator: context.coordinator)
    }

    func updateNSView(_ nsView: LumenWheelView, context: Context) {
        updateWheel(nsView, coordinator: context.coordinator)
    }
}
#endif
