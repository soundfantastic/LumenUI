import SwiftUI

// SwiftUI wrappers for the strobe tuner, pad grid, waveform editor and
// vectorscope. Each takes exactly the size SwiftUI gives it (sizeThatFits).

// MARK: - Tuner

/// SwiftUI strobe tuner backed by `LumenTunerView`.
///
///     LumenTuner(frequency: detector.pitch, targets: LumenTuner.guitar)
public struct LumenTuner: View {
    let frequency: Double?
    let reference: Double
    let targets: [Int]

    /// Standard guitar tuning, E2 A2 D3 G3 B3 E4.
    public static let guitar = [40, 45, 50, 55, 59, 64]
    /// Standard bass tuning, E1 A1 D2 G2.
    public static let bass = [28, 33, 38, 43]

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - frequency: detected pitch in Hz, nil without signal.
    ///   - targets: MIDI notes to tune to; empty for chromatic.
    public init(frequency: Double?, reference: Double = 440, targets: [Int] = []) {
        self.frequency = frequency
        self.reference = reference
        self.targets = targets
    }

    public var body: some View {
        LumenTunerRepresentable(tuner: self, style: style, isEnabled: isEnabled, reduceMotion: reduceMotion)
    }
}

@MainActor
struct LumenTunerRepresentable {
    let tuner: LumenTuner
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool

    private func make() -> LumenTunerView {
        let view = LumenTunerView(frame: .zero)
        update(view)
        return view
    }

    private func update(_ view: LumenTunerView) {
        if view.reference != tuner.reference { view.reference = tuner.reference }
        if view.targets != tuner.targets { view.targets = tuner.targets }
        if view.frequency != tuner.frequency { view.frequency = tuner.frequency }
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion
    }
}

// MARK: - Pad grid

/// A pad hit to show, e.g. from a sequencer or MIDI. Give each hit a new
/// `id` so repeated hits on the same pad flash again.
public struct LumenPadFlash: Equatable, Sendable {
    public var pad: Int
    public var velocity: Float
    public var id: Int

    public init(pad: Int, velocity: Float = 0.9, id: Int) {
        self.pad = pad
        self.velocity = velocity
        self.id = id
    }
}

/// SwiftUI pad grid backed by `LumenPadGridView`.
///
///     LumenPadGrid(columns: 4, rows: 4, titles: names, playing: loops) { pad, velocity in
///         sampler.play(pad, velocity)
///     }
public struct LumenPadGrid: View {
    let columns: Int
    let rows: Int
    let titles: [String]
    let empty: Set<Int>
    let playing: Set<Int>
    let flash: LumenPadFlash?
    let onPadDown: (Int, Float) -> Void
    let onPadUp: (Int) -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - empty: pads drawn as empty slots.
    ///   - playing: pads that pulse (looping clips).
    public init(columns: Int = 4, rows: Int = 4, titles: [String] = [], empty: Set<Int> = [],
                playing: Set<Int> = [], flash: LumenPadFlash? = nil,
                onPadDown: @escaping (Int, Float) -> Void = { _, _ in },
                onPadUp: @escaping (Int) -> Void = { _ in }) {
        self.columns = columns
        self.rows = rows
        self.titles = titles
        self.empty = empty
        self.playing = playing
        self.flash = flash
        self.onPadDown = onPadDown
        self.onPadUp = onPadUp
    }

    public var body: some View {
        LumenPadGridRepresentable(grid: self, style: style, isEnabled: isEnabled, reduceMotion: reduceMotion)
    }
}

@MainActor
struct LumenPadGridRepresentable {
    let grid: LumenPadGrid
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool

    final class Coordinator {
        var grid: LumenPadGrid?
        var lastFlash: Int?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    private func make(_ coordinator: Coordinator) -> LumenPadGridView {
        let view = LumenPadGridView(frame: .zero)
        view.onPadDown = { coordinator.grid?.onPadDown($0, $1) }
        view.onPadUp = { coordinator.grid?.onPadUp($0) }
        update(view, coordinator)
        return view
    }

    private func update(_ view: LumenPadGridView, _ coordinator: Coordinator) {
        coordinator.grid = grid
        if view.columns != grid.columns { view.columns = grid.columns }
        if view.rows != grid.rows { view.rows = grid.rows }
        if view.titles != grid.titles { view.titles = grid.titles }
        let states: [LumenPadGridView.PadState] = (0..<view.padCount).map {
            grid.empty.contains($0) ? .empty : grid.playing.contains($0) ? .playing : .loaded
        }
        if view.states != states { view.states = states }
        if let flash = grid.flash, flash.id != coordinator.lastFlash {
            coordinator.lastFlash = flash.id
            view.trigger(flash.pad, velocity: flash.velocity)
        }
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion
    }
}

// MARK: - Waveform editor

/// SwiftUI waveform editor backed by `LumenWaveformView`.
///
///     LumenWaveformEditor(samples: buffer, selection: $region, isLooping: true,
///                         playhead: position) { player.seek(to: $0) }
public struct LumenWaveformEditor: View {
    let samples: [Float]
    let sampleRate: Double
    @Binding var selection: ClosedRange<Int>?
    let isLooping: Bool
    let playhead: Int?
    let onSeek: (Int) -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(samples: [Float], sampleRate: Double = 48_000, selection: Binding<ClosedRange<Int>?>,
                isLooping: Bool = false, playhead: Int? = nil, onSeek: @escaping (Int) -> Void = { _ in }) {
        self.samples = samples
        self.sampleRate = sampleRate
        self._selection = selection
        self.isLooping = isLooping
        self.playhead = playhead
        self.onSeek = onSeek
    }

    public var body: some View {
        LumenWaveformRepresentable(editor: self, selection: $selection, style: style,
                                   isEnabled: isEnabled, reduceMotion: reduceMotion)
    }
}

@MainActor
struct LumenWaveformRepresentable {
    let editor: LumenWaveformEditor
    @Binding var selection: ClosedRange<Int>?
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool

    final class Coordinator {
        var editor: LumenWaveformEditor?
        var selection: Binding<ClosedRange<Int>?>?
        var sampleCount = -1
        var firstSamples: [Float] = []
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    private func make(_ coordinator: Coordinator) -> LumenWaveformView {
        let view = LumenWaveformView(frame: .zero)
        view.onSelectionChange = { coordinator.selection?.wrappedValue = $0 }
        view.onSeek = { coordinator.editor?.onSeek($0) }
        update(view, coordinator)
        return view
    }

    private func update(_ view: LumenWaveformView, _ coordinator: Coordinator) {
        coordinator.editor = editor
        coordinator.selection = $selection
        // Comparing whole buffers on every update would be slow; a changed
        // count or start is a new buffer.
        let head = Array(editor.samples.prefix(64))
        if coordinator.sampleCount != editor.samples.count || coordinator.firstSamples != head {
            coordinator.sampleCount = editor.samples.count
            coordinator.firstSamples = head
            view.samples = editor.samples
        }
        if view.sampleRate != editor.sampleRate { view.sampleRate = editor.sampleRate }
        if view.selection != selection { view.selection = selection }
        if view.isLooping != editor.isLooping { view.isLooping = editor.isLooping }
        view.playhead = editor.playhead
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion
    }
}

// MARK: - Vectorscope

/// SwiftUI vectorscope backed by `LumenVectorscopeView`.
///
///     LumenVectorscope(source: stereoTap)
public struct LumenVectorscope: View {
    let source: LumenStereoSource
    let gain: Float
    let persistence: Double

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(source: LumenStereoSource, gain: Float = 1, persistence: Double = 0.12) {
        self.source = source
        self.gain = gain
        self.persistence = persistence
    }

    public var body: some View {
        LumenVectorscopeRepresentable(scope: self, style: style, isEnabled: isEnabled, reduceMotion: reduceMotion)
    }
}

@MainActor
struct LumenVectorscopeRepresentable {
    let scope: LumenVectorscope
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool

    private func make() -> LumenVectorscopeView {
        let view = LumenVectorscopeView(frame: .zero)
        update(view)
        return view
    }

    private func update(_ view: LumenVectorscopeView) {
        if view.source !== scope.source { view.source = scope.source }
        view.gain = scope.gain
        view.persistence = scope.persistence
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion
    }
}

// MARK: - Platform

#if canImport(UIKit)
extension LumenTunerRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenTunerView { make() }
    func updateUIView(_ uiView: LumenTunerView, context: Context) { update(uiView) }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LumenTunerView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 320, height: proposal.height ?? 170)
    }
}

extension LumenPadGridRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenPadGridView { make(context.coordinator) }
    func updateUIView(_ uiView: LumenPadGridView, context: Context) { update(uiView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LumenPadGridView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 240, height: proposal.height ?? 240)
    }
}

extension LumenWaveformRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenWaveformView { make(context.coordinator) }
    func updateUIView(_ uiView: LumenWaveformView, context: Context) { update(uiView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LumenWaveformView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 360, height: proposal.height ?? 160)
    }
}

extension LumenVectorscopeRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenVectorscopeView { make() }
    func updateUIView(_ uiView: LumenVectorscopeView, context: Context) { update(uiView) }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LumenVectorscopeView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 220, height: proposal.height ?? 240)
    }
}
#elseif canImport(AppKit)
extension LumenTunerRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenTunerView { make() }
    func updateNSView(_ nsView: LumenTunerView, context: Context) { update(nsView) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LumenTunerView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 320, height: proposal.height ?? 170)
    }
}

extension LumenPadGridRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenPadGridView { make(context.coordinator) }
    func updateNSView(_ nsView: LumenPadGridView, context: Context) { update(nsView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LumenPadGridView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 240, height: proposal.height ?? 240)
    }
}

extension LumenWaveformRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenWaveformView { make(context.coordinator) }
    func updateNSView(_ nsView: LumenWaveformView, context: Context) { update(nsView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LumenWaveformView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 360, height: proposal.height ?? 160)
    }
}

extension LumenVectorscopeRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenVectorscopeView { make() }
    func updateNSView(_ nsView: LumenVectorscopeView, context: Context) { update(nsView) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LumenVectorscopeView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 220, height: proposal.height ?? 240)
    }
}
#endif
