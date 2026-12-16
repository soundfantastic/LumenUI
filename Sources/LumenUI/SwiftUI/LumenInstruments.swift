import SwiftUI

// SwiftUI wrappers for the piano, EQ, step sequencer and fretboard.
// Each takes exactly the size SwiftUI gives it (sizeThatFits), so frames work.

// MARK: - Piano

/// SwiftUI piano keyboard backed by `LumenPianoView`.
///
///     LumenPiano(lowestNote: 48, keyCount: 25, scale: [0, 2, 4, 5, 7, 9, 11], root: 0,
///                playing: midiNotes) { note, velocity in synth.noteOn(note, velocity) }
///                onNoteOff: { synth.noteOff($0) }
public struct LumenPiano: View {
    let lowestNote: Int
    let keyCount: Int
    let scale: Set<Int>
    let root: Int?
    let playing: Set<Int>
    let onNoteOn: (Int, Float) -> Void
    let onNoteOff: (Int) -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameter playing: notes to show as held, e.g. from MIDI input.
    public init(lowestNote: Int = 48, keyCount: Int = 25, scale: Set<Int> = [], root: Int? = nil,
                playing: Set<Int> = [],
                onNoteOn: @escaping (Int, Float) -> Void = { _, _ in },
                onNoteOff: @escaping (Int) -> Void = { _ in }) {
        self.lowestNote = lowestNote
        self.keyCount = keyCount
        self.scale = scale
        self.root = root
        self.playing = playing
        self.onNoteOn = onNoteOn
        self.onNoteOff = onNoteOff
    }

    public var body: some View {
        LumenPianoRepresentable(piano: self, style: style, isEnabled: isEnabled, reduceMotion: reduceMotion)
    }
}

@MainActor
struct LumenPianoRepresentable {
    let piano: LumenPiano
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool

    final class Coordinator {
        var piano: LumenPiano?
        var shown: Set<Int> = []
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    private func make(_ coordinator: Coordinator) -> LumenPianoView {
        let view = LumenPianoView(frame: .zero)
        view.onNoteOn = { coordinator.piano?.onNoteOn($0, $1) }
        view.onNoteOff = { coordinator.piano?.onNoteOff($0) }
        update(view, coordinator)
        return view
    }

    private func update(_ view: LumenPianoView, _ coordinator: Coordinator) {
        coordinator.piano = piano
        if view.lowestNote != piano.lowestNote { view.lowestNote = piano.lowestNote }
        if view.keyCount < piano.keyCount || view.keyCount > piano.keyCount + 1 { view.keyCount = piano.keyCount }
        view.scale = piano.scale
        view.root = piano.root
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion
        for note in piano.playing.subtracting(coordinator.shown) { view.noteOn(note) }
        for note in coordinator.shown.subtracting(piano.playing) { view.noteOff(note) }
        coordinator.shown = piano.playing
    }
}

// MARK: - EQ

/// SwiftUI parametric EQ backed by `LumenEQView`.
///
///     LumenEQ(bands: $bands, source: analyzer)
public struct LumenEQ: View {
    @Binding var bands: [LumenEQBand]
    let source: LumenScopeSource?
    let isLive: Bool
    let onEditingChanged: (Bool) -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(bands: Binding<[LumenEQBand]>, source: LumenScopeSource? = nil, isLive: Bool = true,
                onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self._bands = bands
        self.source = source
        self.isLive = isLive
        self.onEditingChanged = onEditingChanged
    }

    public var body: some View {
        LumenEQRepresentable(bands: $bands, source: source, isLive: isLive, onEditingChanged: onEditingChanged,
                             style: style, isEnabled: isEnabled, reduceMotion: reduceMotion)
    }
}

@MainActor
struct LumenEQRepresentable {
    @Binding var bands: [LumenEQBand]
    let source: LumenScopeSource?
    let isLive: Bool
    let onEditingChanged: (Bool) -> Void
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool

    final class Coordinator {
        var bands: Binding<[LumenEQBand]>?
        var onEditingChanged: ((Bool) -> Void)?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    private func make(_ coordinator: Coordinator) -> LumenEQView {
        let view = LumenEQView(frame: .zero)
        view.onChange = { coordinator.bands?.wrappedValue = $0 }
        view.onEditingChanged = { coordinator.onEditingChanged?($0) }
        update(view, coordinator)
        return view
    }

    private func update(_ view: LumenEQView, _ coordinator: Coordinator) {
        coordinator.bands = $bands
        coordinator.onEditingChanged = onEditingChanged
        if view.bands != bands { view.bands = bands }
        if view.source !== source { view.source = source }
        view.isLive = isLive
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion
    }
}

// MARK: - Step sequencer

/// SwiftUI step sequencer backed by `LumenSequencerView`.
///
///     LumenSequencer(pattern: $pattern, rows: ["Kick", "Snare", "Hat"], playhead: isPlaying ? step : nil)
public struct LumenSequencer: View {
    @Binding var pattern: [[LumenStep]]
    let rows: [String]
    let steps: Int
    let playhead: Double?
    let stepsPerBeat: Int

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(pattern: Binding<[[LumenStep]]>, rows: [String], steps: Int = 16,
                playhead: Double? = nil, stepsPerBeat: Int = 4) {
        self._pattern = pattern
        self.rows = rows
        self.steps = steps
        self.playhead = playhead
        self.stepsPerBeat = stepsPerBeat
    }

    public var body: some View {
        LumenSequencerRepresentable(pattern: $pattern, rows: rows, steps: steps, playhead: playhead,
                                    stepsPerBeat: stepsPerBeat, style: style, isEnabled: isEnabled,
                                    reduceMotion: reduceMotion)
    }
}

@MainActor
struct LumenSequencerRepresentable {
    @Binding var pattern: [[LumenStep]]
    let rows: [String]
    let steps: Int
    let playhead: Double?
    let stepsPerBeat: Int
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool

    final class Coordinator {
        var pattern: Binding<[[LumenStep]]>?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    private func make(_ coordinator: Coordinator) -> LumenSequencerView {
        let view = LumenSequencerView(frame: .zero)
        view.onChange = { coordinator.pattern?.wrappedValue = $0 }
        update(view, coordinator)
        return view
    }

    private func update(_ view: LumenSequencerView, _ coordinator: Coordinator) {
        coordinator.pattern = $pattern
        if view.rowNames != rows { view.rowNames = rows }
        if view.stepCount != steps { view.stepCount = steps }
        if view.pattern != pattern { view.pattern = pattern }
        view.playhead = playhead
        view.stepsPerBeat = stepsPerBeat
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion
    }
}

// MARK: - Fretboard

/// SwiftUI fretboard backed by `LumenFretboardView`.
///
///     LumenFretboard(scale: [9, 0, 2, 4, 7], root: 9, playing: detectedNotes) { string, fret, note in … }
public struct LumenFretboard: View {
    let tuning: [Int]
    let frets: Int
    let scale: Set<Int>
    let root: Int?
    let playing: Set<Int>
    let onPluck: (Int, Int, Int) -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameter playing: notes to show as plucked when they appear, e.g. from pitch detection.
    public init(tuning: [Int] = [40, 45, 50, 55, 59, 64], frets: Int = 12, scale: Set<Int> = [], root: Int? = nil,
                playing: Set<Int> = [], onPluck: @escaping (_ string: Int, _ fret: Int, _ note: Int) -> Void = { _, _, _ in }) {
        self.tuning = tuning
        self.frets = frets
        self.scale = scale
        self.root = root
        self.playing = playing
        self.onPluck = onPluck
    }

    public var body: some View {
        LumenFretboardRepresentable(board: self, style: style, isEnabled: isEnabled, reduceMotion: reduceMotion)
    }
}

@MainActor
struct LumenFretboardRepresentable {
    let board: LumenFretboard
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool

    final class Coordinator {
        var board: LumenFretboard?
        var shown: Set<Int> = []
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    private func make(_ coordinator: Coordinator) -> LumenFretboardView {
        let view = LumenFretboardView(frame: .zero)
        view.onPluck = { coordinator.board?.onPluck($0, $1, $2) }
        update(view, coordinator)
        return view
    }

    private func update(_ view: LumenFretboardView, _ coordinator: Coordinator) {
        coordinator.board = board
        if view.tuning != board.tuning { view.tuning = board.tuning }
        if view.fretCount != board.frets { view.fretCount = board.frets }
        view.scale = board.scale
        view.root = board.root
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion
        for note in board.playing.subtracting(coordinator.shown) { view.play(note: note) }
        coordinator.shown = board.playing
    }
}

// MARK: - Platform

#if canImport(UIKit)
extension LumenPianoRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenPianoView { make(context.coordinator) }
    func updateUIView(_ uiView: LumenPianoView, context: Context) { update(uiView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LumenPianoView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 360, height: proposal.height ?? 140)
    }
}

extension LumenEQRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenEQView { make(context.coordinator) }
    func updateUIView(_ uiView: LumenEQView, context: Context) { update(uiView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LumenEQView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 360, height: proposal.height ?? 200)
    }
}

extension LumenSequencerRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenSequencerView { make(context.coordinator) }
    func updateUIView(_ uiView: LumenSequencerView, context: Context) { update(uiView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LumenSequencerView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 360, height: proposal.height ?? 160)
    }
}

extension LumenFretboardRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenFretboardView { make(context.coordinator) }
    func updateUIView(_ uiView: LumenFretboardView, context: Context) { update(uiView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LumenFretboardView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 360, height: proposal.height ?? 150)
    }
}
#elseif canImport(AppKit)
extension LumenPianoRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenPianoView { make(context.coordinator) }
    func updateNSView(_ nsView: LumenPianoView, context: Context) { update(nsView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LumenPianoView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 360, height: proposal.height ?? 140)
    }
}

extension LumenEQRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenEQView { make(context.coordinator) }
    func updateNSView(_ nsView: LumenEQView, context: Context) { update(nsView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LumenEQView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 360, height: proposal.height ?? 200)
    }
}

extension LumenSequencerRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenSequencerView { make(context.coordinator) }
    func updateNSView(_ nsView: LumenSequencerView, context: Context) { update(nsView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LumenSequencerView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 360, height: proposal.height ?? 160)
    }
}

extension LumenFretboardRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenFretboardView { make(context.coordinator) }
    func updateNSView(_ nsView: LumenFretboardView, context: Context) { update(nsView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LumenFretboardView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 360, height: proposal.height ?? 150)
    }
}
#endif
