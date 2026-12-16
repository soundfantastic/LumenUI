import SwiftUI

/// SwiftUI level meter backed by `LumenMeterView`.
///
///     let meters = LumenMeterSource()       // feed it from your audio code
///
///     LumenMeter("Master", source: meters)
///         .frame(width: 44, height: 220)
///
///     LumenMeter("Send", levels: [0.5, 0.4], segments: 0, orientation: .horizontal)
///         .frame(width: 240, height: 28)
public struct LumenMeter: View {
    public typealias Orientation = LumenMeterView.Orientation

    private let label: String
    private let source: LumenMeterSource?
    private let levels: [Double]?
    private let segments: Int
    private let orientation: Orientation
    private let minDecibels: Double
    private let maxDecibels: Double
    private let showsClipLight: Bool
    private let isLive: Bool
    private let onClipChange: (Bool) -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Live meter fed by a `LumenMeterSource`.
    public init(_ label: String = "Level",
                source: LumenMeterSource,
                segments: Int = 24,
                orientation: Orientation = .vertical,
                minDecibels: Double = -60,
                maxDecibels: Double = 0,
                showsClipLight: Bool = true,
                isLive: Bool = true,
                onClipChange: @escaping (Bool) -> Void = { _ in }) {
        self.label = label
        self.source = source
        self.levels = nil
        self.segments = segments
        self.orientation = orientation
        self.minDecibels = minDecibels
        self.maxDecibels = maxDecibels
        self.showsClipLight = showsClipLight
        self.isLive = isLive
        self.onClipChange = onClipChange
    }

    /// Meter driven by SwiftUI state: one linear amplitude per channel (1.0 = 0 dBFS).
    public init(_ label: String = "Level",
                levels: [Double],
                segments: Int = 24,
                orientation: Orientation = .vertical,
                minDecibels: Double = -60,
                maxDecibels: Double = 0,
                showsClipLight: Bool = true,
                onClipChange: @escaping (Bool) -> Void = { _ in }) {
        self.label = label
        self.source = nil
        self.levels = levels
        self.segments = segments
        self.orientation = orientation
        self.minDecibels = minDecibels
        self.maxDecibels = maxDecibels
        self.showsClipLight = showsClipLight
        self.isLive = false
        self.onClipChange = onClipChange
    }

    public var body: some View {
        LumenMeterRepresentable(label: label,
                                source: source,
                                levels: levels,
                                segments: segments,
                                orientation: orientation,
                                minDecibels: minDecibels,
                                maxDecibels: maxDecibels,
                                showsClipLight: showsClipLight,
                                isLive: isLive,
                                style: style,
                                isEnabled: isEnabled,
                                reduceMotion: reduceMotion,
                                onClipChange: onClipChange)
    }
}

@MainActor
struct LumenMeterRepresentable {
    let label: String
    let source: LumenMeterSource?
    let levels: [Double]?
    let segments: Int
    let orientation: LumenMeterView.Orientation
    let minDecibels: Double
    let maxDecibels: Double
    let showsClipLight: Bool
    let isLive: Bool
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool
    let onClipChange: (Bool) -> Void

    final class Coordinator {
        /// Used when the meter is driven by `levels` instead of a source.
        let ownSource = LumenMeterSource()
        var onClipChange: (Bool) -> Void = { _ in }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    private func makeMeter(coordinator: Coordinator) -> LumenMeterView {
        let view = LumenMeterView(frame: .zero)
        view.onClipChange = { coordinator.onClipChange($0) }
        updateMeter(view, coordinator: coordinator)
        return view
    }

    private func updateMeter(_ view: LumenMeterView, coordinator: Coordinator) {
        coordinator.onClipChange = onClipChange

        view.label = label
        view.segments = segments
        view.orientation = orientation
        view.minDecibels = minDecibels
        view.maxDecibels = maxDecibels
        view.showsClipLight = showsClipLight
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion

        let target: LumenMeterSource
        if let levels {
            target = coordinator.ownSource
            target.push(peaks: levels.map(Float.init))
        } else {
            target = source ?? coordinator.ownSource
        }
        if view.source !== target { view.source = target }

        if view.isLive != isLive { view.isLive = isLive }
        if levels != nil { view.setNeedsRender() }
    }
}

#if canImport(UIKit)
extension LumenMeterRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenMeterView {
        makeMeter(coordinator: context.coordinator)
    }

    func updateUIView(_ uiView: LumenMeterView, context: Context) {
        updateMeter(uiView, coordinator: context.coordinator)
    }
}
#elseif canImport(AppKit)
extension LumenMeterRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenMeterView {
        makeMeter(coordinator: context.coordinator)
    }

    func updateNSView(_ nsView: LumenMeterView, context: Context) {
        updateMeter(nsView, coordinator: context.coordinator)
    }
}
#endif
