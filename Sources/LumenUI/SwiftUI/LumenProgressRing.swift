import SwiftUI

/// SwiftUI progress ring backed by `LumenProgressRingView`.
///
///     LumenProgressRing("Upload", value: progress)      // determinate, 0...1
///         .frame(width: 120)
///
///     LumenProgressRing("Loading")                       // indeterminate
///         .frame(width: 44)
public struct LumenProgressRing: View {
    private let label: String
    private let value: Double?
    private let lineWidth: CGFloat?
    private let showsPercentage: Bool

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `value` 0...1, or nil for an indeterminate ring.
    public init(_ label: String = "Progress",
                value: Double? = nil,
                lineWidth: CGFloat? = nil,
                showsPercentage: Bool = true) {
        self.label = label
        self.value = value
        self.lineWidth = lineWidth
        self.showsPercentage = showsPercentage
    }

    public var body: some View {
        LumenProgressRingRepresentable(label: label,
                                       value: value,
                                       lineWidth: lineWidth,
                                       showsPercentage: showsPercentage,
                                       style: style,
                                       isEnabled: isEnabled,
                                       reduceMotion: reduceMotion)
            .aspectRatio(1, contentMode: .fit)
    }
}

@MainActor
struct LumenProgressRingRepresentable {
    let label: String
    let value: Double?
    let lineWidth: CGFloat?
    let showsPercentage: Bool
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool

    private func update(_ view: LumenProgressRingView) {
        view.label = label
        view.isIndeterminate = value == nil
        if let value { view.value = value }
        view.lineWidth = lineWidth
        view.showsPercentage = showsPercentage
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion
    }
}

#if canImport(UIKit)
extension LumenProgressRingRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenProgressRingView {
        let view = LumenProgressRingView(frame: .zero)
        update(view)
        return view
    }

    func updateUIView(_ uiView: LumenProgressRingView, context: Context) {
        update(uiView)
    }
}
#elseif canImport(AppKit)
extension LumenProgressRingRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenProgressRingView {
        let view = LumenProgressRingView(frame: .zero)
        update(view)
        return view
    }

    func updateNSView(_ nsView: LumenProgressRingView, context: Context) {
        update(nsView)
    }
}
#endif
