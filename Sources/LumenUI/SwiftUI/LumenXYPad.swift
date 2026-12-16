import SwiftUI

/// SwiftUI XY pad backed by `LumenXYPadView`.
///
///     LumenXYPad("Filter", x: $cutoff, y: $resonance)
///         .frame(width: 240, height: 240)
///
///     LumenXYPad("Joystick", x: $jx, y: $jy, in: -1...1, -1...1,
///                defaultX: 0, defaultY: 0, springsBack: true)
public struct LumenXYPad: View {
    @Binding private var x: Double
    @Binding private var y: Double
    private let label: String
    private let xRange: ClosedRange<Double>
    private let yRange: ClosedRange<Double>
    private let defaultX: Double?
    private let defaultY: Double?
    private let springsBack: Bool
    private let gridDivisions: Int
    private let onEditingChanged: (Bool) -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ label: String = "XY pad",
                x: Binding<Double>,
                y: Binding<Double>,
                in xRange: ClosedRange<Double> = 0...1,
                _ yRange: ClosedRange<Double> = 0...1,
                defaultX: Double? = nil,
                defaultY: Double? = nil,
                springsBack: Bool = false,
                gridDivisions: Int = 4,
                onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self._x = x
        self._y = y
        self.label = label
        self.xRange = xRange
        self.yRange = yRange
        self.defaultX = defaultX
        self.defaultY = defaultY
        self.springsBack = springsBack
        self.gridDivisions = gridDivisions
        self.onEditingChanged = onEditingChanged
    }

    public var body: some View {
        LumenXYPadRepresentable(x: $x,
                                y: $y,
                                label: label,
                                xRange: xRange,
                                yRange: yRange,
                                defaultX: defaultX,
                                defaultY: defaultY,
                                springsBack: springsBack,
                                gridDivisions: gridDivisions,
                                style: style,
                                isEnabled: isEnabled,
                                reduceMotion: reduceMotion,
                                onEditingChanged: onEditingChanged)
    }
}

@MainActor
struct LumenXYPadRepresentable {
    @Binding var x: Double
    @Binding var y: Double
    let label: String
    let xRange: ClosedRange<Double>
    let yRange: ClosedRange<Double>
    let defaultX: Double?
    let defaultY: Double?
    let springsBack: Bool
    let gridDivisions: Int
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool
    let onEditingChanged: (Bool) -> Void

    final class Coordinator {
        var x: Binding<Double>
        var y: Binding<Double>
        var onEditingChanged: (Bool) -> Void

        init(x: Binding<Double>, y: Binding<Double>, onEditingChanged: @escaping (Bool) -> Void) {
            self.x = x
            self.y = y
            self.onEditingChanged = onEditingChanged
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(x: $x, y: $y, onEditingChanged: onEditingChanged)
    }

    private func makePad(coordinator: Coordinator) -> LumenXYPadView {
        let view = LumenXYPadView(frame: .zero)
        view.onValueChange = { newX, newY in
            coordinator.x.wrappedValue = newX
            coordinator.y.wrappedValue = newY
        }
        view.onEditingChanged = { coordinator.onEditingChanged($0) }
        updatePad(view, coordinator: coordinator)
        return view
    }

    private func updatePad(_ view: LumenXYPadView, coordinator: Coordinator) {
        coordinator.x = $x
        coordinator.y = $y
        coordinator.onEditingChanged = onEditingChanged

        view.label = label
        view.xRange = xRange
        view.yRange = yRange
        view.defaultX = defaultX
        view.defaultY = defaultY
        view.springsBack = springsBack
        view.gridDivisions = gridDivisions
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion

        if !view.isTracking && (view.x != x || view.y != y) {
            view.setPosition(x: x, y: y)
        }
    }
}

#if canImport(UIKit)
extension LumenXYPadRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenXYPadView {
        makePad(coordinator: context.coordinator)
    }

    func updateUIView(_ uiView: LumenXYPadView, context: Context) {
        updatePad(uiView, coordinator: context.coordinator)
    }
}
#elseif canImport(AppKit)
extension LumenXYPadRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenXYPadView {
        makePad(coordinator: context.coordinator)
    }

    func updateNSView(_ nsView: LumenXYPadView, context: Context) {
        updatePad(nsView, coordinator: context.coordinator)
    }
}
#endif
