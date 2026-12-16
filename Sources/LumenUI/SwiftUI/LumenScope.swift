import SwiftUI

/// SwiftUI spectrum analyzer / oscilloscope backed by `LumenScopeView`.
///
///     let source = LumenScopeSource()      // feed it from your audio code
///
///     LumenScope("Spectrum", source: source)
///         .frame(height: 140)
///
///     LumenScope("Scope", source: source, mode: .waveform)
///         .lumenStyle(.ember)
public struct LumenScope: View {
    public typealias Mode = LumenScopeView.Mode

    private let label: String
    private let source: LumenScopeSource
    private let mode: Mode
    private let bandCount: Int
    private let minDecibels: Double
    private let maxDecibels: Double
    private let showsPeaks: Bool
    private let isLive: Bool

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ label: String = "Spectrum",
                source: LumenScopeSource,
                mode: Mode = .bars,
                bandCount: Int = 48,
                minDecibels: Double = -80,
                maxDecibels: Double = 0,
                showsPeaks: Bool = true,
                isLive: Bool = true) {
        self.label = label
        self.source = source
        self.mode = mode
        self.bandCount = bandCount
        self.minDecibels = minDecibels
        self.maxDecibels = maxDecibels
        self.showsPeaks = showsPeaks
        self.isLive = isLive
    }

    public var body: some View {
        LumenScopeRepresentable(label: label,
                                source: source,
                                mode: mode,
                                bandCount: bandCount,
                                minDecibels: minDecibels,
                                maxDecibels: maxDecibels,
                                showsPeaks: showsPeaks,
                                isLive: isLive,
                                style: style,
                                isEnabled: isEnabled,
                                reduceMotion: reduceMotion)
    }
}

@MainActor
struct LumenScopeRepresentable {
    let label: String
    let source: LumenScopeSource
    let mode: LumenScopeView.Mode
    let bandCount: Int
    let minDecibels: Double
    let maxDecibels: Double
    let showsPeaks: Bool
    let isLive: Bool
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool

    private func update(_ view: LumenScopeView) {
        view.label = label
        if view.source !== source { view.source = source }
        view.mode = mode
        view.bandCount = bandCount
        view.minDecibels = minDecibels
        view.maxDecibels = maxDecibels
        view.showsPeaks = showsPeaks
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion
        if view.isLive != isLive { view.isLive = isLive }
    }
}

#if canImport(UIKit)
extension LumenScopeRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenScopeView {
        let view = LumenScopeView(frame: .zero)
        update(view)
        return view
    }

    func updateUIView(_ uiView: LumenScopeView, context: Context) {
        update(uiView)
    }
}
#elseif canImport(AppKit)
extension LumenScopeRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenScopeView {
        let view = LumenScopeView(frame: .zero)
        update(view)
        return view
    }

    func updateNSView(_ nsView: LumenScopeView, context: Context) {
        update(nsView)
    }
}
#endif
