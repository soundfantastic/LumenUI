import SwiftUI

/// SwiftUI liquid gauge backed by `LumenGaugeView`.
///
///     LumenLiquidGauge("Storage", value: used)             // 0...1, capsule
///         .frame(width: 90, height: 180)
///
///     LumenLiquidGauge("Battery", value: charge, shape: .circle, respondsToTilt: true)
///         .frame(width: 160, height: 160)
public struct LumenLiquidGauge: View {
    public typealias Shape = LumenGaugeView.Shape

    private let label: String
    private let value: Double
    private let shape: Shape
    private let showsPercentage: Bool
    private let respondsToTilt: Bool

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ label: String = "Level",
                value: Double,
                shape: Shape = .capsule,
                showsPercentage: Bool = true,
                respondsToTilt: Bool = false) {
        self.label = label
        self.value = value
        self.shape = shape
        self.showsPercentage = showsPercentage
        self.respondsToTilt = respondsToTilt
    }

    public var body: some View {
        LumenGaugeRepresentable(label: label,
                                value: value,
                                shape: shape,
                                showsPercentage: showsPercentage,
                                respondsToTilt: respondsToTilt,
                                style: style,
                                isEnabled: isEnabled,
                                reduceMotion: reduceMotion)
    }
}

@MainActor
struct LumenGaugeRepresentable {
    let label: String
    let value: Double
    let shape: LumenGaugeView.Shape
    let showsPercentage: Bool
    let respondsToTilt: Bool
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool

    private func update(_ view: LumenGaugeView) {
        view.label = label
        view.value = value
        view.shape = shape
        view.showsPercentage = showsPercentage
        if view.respondsToTilt != respondsToTilt { view.respondsToTilt = respondsToTilt }
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion
    }
}

#if canImport(UIKit)
extension LumenGaugeRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenGaugeView {
        let view = LumenGaugeView(frame: .zero)
        update(view)
        return view
    }

    func updateUIView(_ uiView: LumenGaugeView, context: Context) {
        update(uiView)
    }
}
#elseif canImport(AppKit)
extension LumenGaugeRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenGaugeView {
        let view = LumenGaugeView(frame: .zero)
        update(view)
        return view
    }

    func updateNSView(_ nsView: LumenGaugeView, context: Context) {
        update(nsView)
    }
}
#endif
