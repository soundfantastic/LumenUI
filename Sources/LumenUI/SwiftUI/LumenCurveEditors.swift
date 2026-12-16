import SwiftUI

// SwiftUI curve editors backed by `LumenCurveEditorView`, one type per kind.
// Each takes exactly the size SwiftUI gives it.

/// Cubic-Bézier timing curve with two handles and a ball that runs it.
///
///     @State var easing = LumenEasing.ease
///     LumenEasingEditor(easing: $easing)
///         .frame(width: 300, height: 200)
public struct LumenEasingEditor: View {
    private let model: LumenCurveRepresentable.Model
    public init(easing: Binding<LumenEasing>, showsPreview: Bool = true) {
        model = .init(variant: .easing, easing: easing, showsPreview: showsPreview)
    }
    public var body: some View { LumenCurveRepresentable(model: model) }
}

/// Free points joined by a smooth curve. Points are normalized (0...1, y up).
///
///     LumenSplineEditor(points: $lfoShape)
public struct LumenSplineEditor: View {
    private let model: LumenCurveRepresentable.Model
    public init(points: Binding<[CGPoint]>) {
        model = .init(variant: .spline, splinePoints: points)
    }
    public var body: some View { LumenCurveRepresentable(model: model) }
}

/// Photo-style tone curves with a channel switcher and a histogram.
///
///     LumenToneCurveEditor(curves: $curves, histogram: image.histogram)
public struct LumenToneCurveEditor: View {
    private let model: LumenCurveRepresentable.Model
    public init(curves: Binding<LumenToneCurves>, channel: Binding<LumenToneCurves.Channel>? = nil,
                histogram: [Float] = []) {
        model = .init(variant: .toneCurve, toneCurves: curves, toneChannel: channel, histogram: histogram)
    }
    public var body: some View { LumenCurveRepresentable(model: model) }
}

/// Breakpoints with bendable segments and an optional playhead.
///
///     LumenAutomationLane(points: $cutoffLane, playhead: transport.position)
public struct LumenAutomationLane: View {
    private let model: LumenCurveRepresentable.Model
    public init(points: Binding<[LumenAutomationPoint]>, playhead: Double? = nil) {
        model = .init(variant: .automation, automation: points, playhead: playhead)
    }
    public var body: some View { LumenCurveRepresentable(model: model) }
}

/// Transfer curve for saturation; drag up and down for drive.
///
///     LumenWaveshaper(drive: $drive)
public struct LumenWaveshaper: View {
    private let model: LumenCurveRepresentable.Model
    public init(drive: Binding<Double>, showsSignal: Bool = true) {
        model = .init(variant: .waveshaper, drive: drive, showsPreview: showsSignal)
    }
    public var body: some View { LumenCurveRepresentable(model: model) }
}

/// A note to show on a velocity curve; give each one a new `id`.
public struct LumenVelocityHit: Equatable, Sendable {
    public var velocity: Int
    public var id: Int
    public init(velocity: Int, id: Int) {
        self.velocity = velocity
        self.id = id
    }
}

/// MIDI velocity response with one bend handle; hits flash on the curve.
///
///     LumenVelocityCurve(bend: $bend, hit: lastNote.map { LumenVelocityHit(velocity: $0.velocity, id: $0.id) })
public struct LumenVelocityCurve: View {
    private let model: LumenCurveRepresentable.Model
    public init(bend: Binding<Double>, hit: LumenVelocityHit? = nil) {
        model = .init(variant: .velocity, velocityBend: bend, hit: hit)
    }
    public var body: some View { LumenCurveRepresentable(model: model) }
}

/// Spring response: drag sideways for damping, up and down for stiffness.
///
///     LumenSpringEditor(stiffness: $stiffness, damping: $damping)
public struct LumenSpringEditor: View {
    private let model: LumenCurveRepresentable.Model
    public init(stiffness: Binding<Double>, damping: Binding<Double>, showsPreview: Bool = true) {
        model = .init(variant: .spring, stiffness: stiffness, damping: damping, showsPreview: showsPreview)
    }
    public var body: some View { LumenCurveRepresentable(model: model) }
}

/// A small pen tool. Anchors are normalized (0...1, y up).
///
///     LumenPenPath(anchors: $anchors, isClosed: $closed)
public struct LumenPenPath: View {
    private let model: LumenCurveRepresentable.Model
    public init(anchors: Binding<[LumenPenAnchor]>, isClosed: Binding<Bool>) {
        model = .init(variant: .pen, penAnchors: anchors, isPathClosed: isClosed)
    }
    public var body: some View { LumenCurveRepresentable(model: model) }
}

// MARK: - Shared representable

@MainActor
struct LumenCurveRepresentable {
    struct Model {
        var variant: LumenCurveEditorView.Variant
        var easing: Binding<LumenEasing>? = nil
        var splinePoints: Binding<[CGPoint]>? = nil
        var toneCurves: Binding<LumenToneCurves>? = nil
        var toneChannel: Binding<LumenToneCurves.Channel>? = nil
        var histogram: [Float] = []
        var automation: Binding<[LumenAutomationPoint]>? = nil
        var playhead: Double? = nil
        var drive: Binding<Double>? = nil
        var velocityBend: Binding<Double>? = nil
        var hit: LumenVelocityHit? = nil
        var stiffness: Binding<Double>? = nil
        var damping: Binding<Double>? = nil
        var penAnchors: Binding<[LumenPenAnchor]>? = nil
        var isPathClosed: Binding<Bool>? = nil
        var showsPreview = true
    }

    let model: Model

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    final class Coordinator {
        var model: Model
        var editing = false
        var lastHit: Int?
        init(model: Model) { self.model = model }
    }

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    private func make(_ coordinator: Coordinator) -> LumenCurveEditorView {
        let view = LumenCurveEditorView(frame: .zero)
        view.variant = model.variant
        view.onChange = { [weak view] in
            guard let view else { return }
            let m = coordinator.model
            m.easing?.wrappedValue = view.easing
            m.splinePoints?.wrappedValue = view.splinePoints
            m.toneCurves?.wrappedValue = view.toneCurves
            m.toneChannel?.wrappedValue = view.toneChannel
            m.automation?.wrappedValue = view.automation
            m.drive?.wrappedValue = view.drive
            m.velocityBend?.wrappedValue = view.velocityBend
            m.stiffness?.wrappedValue = view.stiffness
            m.damping?.wrappedValue = view.damping
            m.penAnchors?.wrappedValue = view.penAnchors
            m.isPathClosed?.wrappedValue = view.isPathClosed
        }
        view.onEditingChanged = { coordinator.editing = $0 }
        update(view, coordinator)
        return view
    }

    private func update(_ view: LumenCurveEditorView, _ coordinator: Coordinator) {
        coordinator.model = model
        let m = model
        if view.variant != m.variant { view.variant = m.variant }
        if !coordinator.editing {
            if let v = m.easing?.wrappedValue, view.easing != v { view.easing = v }
            if let v = m.splinePoints?.wrappedValue, view.splinePoints != v { view.splinePoints = v }
            if let v = m.toneCurves?.wrappedValue, view.toneCurves != v { view.toneCurves = v }
            if let v = m.automation?.wrappedValue, view.automation != v { view.automation = v }
            if let v = m.drive?.wrappedValue, view.drive != v { view.drive = v }
            if let v = m.velocityBend?.wrappedValue, view.velocityBend != v { view.velocityBend = v }
            if let v = m.stiffness?.wrappedValue, view.stiffness != v { view.stiffness = v }
            if let v = m.damping?.wrappedValue, view.damping != v { view.damping = v }
            if let v = m.penAnchors?.wrappedValue, view.penAnchors != v { view.penAnchors = v }
            if let v = m.isPathClosed?.wrappedValue, view.isPathClosed != v { view.isPathClosed = v }
        }
        if let v = m.toneChannel?.wrappedValue, view.toneChannel != v { view.toneChannel = v }
        if view.histogram != m.histogram { view.histogram = m.histogram }
        view.playhead = m.playhead
        view.showsPreview = m.showsPreview
        if let hit = m.hit, hit.id != coordinator.lastHit {
            coordinator.lastHit = hit.id
            view.showHit(velocity: hit.velocity)
        }
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion
    }
}

#if canImport(UIKit)
extension LumenCurveRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenCurveEditorView { make(context.coordinator) }
    func updateUIView(_ uiView: LumenCurveEditorView, context: Context) { update(uiView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LumenCurveEditorView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 300, height: proposal.height ?? 200)
    }
}
#elseif canImport(AppKit)
extension LumenCurveRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenCurveEditorView { make(context.coordinator) }
    func updateNSView(_ nsView: LumenCurveEditorView, context: Context) { update(nsView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LumenCurveEditorView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 300, height: proposal.height ?? 200)
    }
}
#endif
