import SwiftUI

/// SwiftUI ADSR editor backed by `LumenEnvelopeView`.
///
///     @State var amp = LumenEnvelope(attack: 0.02, decay: 0.3, sustain: 0.65, release: 0.8)
///
///     LumenEnvelopeEditor("Amp", envelope: $amp, playhead: notePosition)
///         .frame(width: 320, height: 160)
public struct LumenEnvelopeEditor: View {
    @Binding private var envelope: LumenEnvelope
    private let label: String
    private let maxAttack: Double
    private let maxDecay: Double
    private let maxRelease: Double
    private let curvature: Double
    private let defaultEnvelope: LumenEnvelope?
    private let playhead: LumenEnvelope.Playhead?
    private let onEditingChanged: (Bool) -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ label: String = "Envelope",
                envelope: Binding<LumenEnvelope>,
                maxAttack: Double = 2,
                maxDecay: Double = 2,
                maxRelease: Double = 4,
                curvature: Double = 0.5,
                defaultEnvelope: LumenEnvelope? = nil,
                playhead: LumenEnvelope.Playhead? = nil,
                onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self._envelope = envelope
        self.label = label
        self.maxAttack = maxAttack
        self.maxDecay = maxDecay
        self.maxRelease = maxRelease
        self.curvature = curvature
        self.defaultEnvelope = defaultEnvelope
        self.playhead = playhead
        self.onEditingChanged = onEditingChanged
    }

    public var body: some View {
        LumenEnvelopeRepresentable(envelope: $envelope,
                                   label: label,
                                   maxAttack: maxAttack,
                                   maxDecay: maxDecay,
                                   maxRelease: maxRelease,
                                   curvature: curvature,
                                   defaultEnvelope: defaultEnvelope,
                                   playhead: playhead,
                                   style: style,
                                   isEnabled: isEnabled,
                                   reduceMotion: reduceMotion,
                                   onEditingChanged: onEditingChanged)
    }
}

@MainActor
struct LumenEnvelopeRepresentable {
    @Binding var envelope: LumenEnvelope
    let label: String
    let maxAttack: Double
    let maxDecay: Double
    let maxRelease: Double
    let curvature: Double
    let defaultEnvelope: LumenEnvelope?
    let playhead: LumenEnvelope.Playhead?
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool
    let onEditingChanged: (Bool) -> Void

    final class Coordinator {
        var envelope: Binding<LumenEnvelope>
        var onEditingChanged: (Bool) -> Void

        init(envelope: Binding<LumenEnvelope>, onEditingChanged: @escaping (Bool) -> Void) {
            self.envelope = envelope
            self.onEditingChanged = onEditingChanged
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(envelope: $envelope, onEditingChanged: onEditingChanged)
    }

    private func makeEditor(coordinator: Coordinator) -> LumenEnvelopeView {
        let view = LumenEnvelopeView(frame: .zero)
        view.onValueChange = { coordinator.envelope.wrappedValue = $0 }
        view.onEditingChanged = { coordinator.onEditingChanged($0) }
        updateEditor(view, coordinator: coordinator)
        return view
    }

    private func updateEditor(_ view: LumenEnvelopeView, coordinator: Coordinator) {
        coordinator.envelope = $envelope
        coordinator.onEditingChanged = onEditingChanged

        view.label = label
        view.maxAttack = maxAttack
        view.maxDecay = maxDecay
        view.maxRelease = maxRelease
        view.curvature = curvature
        view.defaultEnvelope = defaultEnvelope
        view.playhead = playhead
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion

        if !view.isTracking && view.envelope != envelope {
            view.envelope = envelope
        }
    }
}

#if canImport(UIKit)
extension LumenEnvelopeRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenEnvelopeView {
        makeEditor(coordinator: context.coordinator)
    }

    func updateUIView(_ uiView: LumenEnvelopeView, context: Context) {
        updateEditor(uiView, coordinator: context.coordinator)
    }
}
#elseif canImport(AppKit)
extension LumenEnvelopeRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenEnvelopeView {
        makeEditor(coordinator: context.coordinator)
    }

    func updateNSView(_ nsView: LumenEnvelopeView, context: Context) {
        updateEditor(nsView, coordinator: context.coordinator)
    }
}
#endif
