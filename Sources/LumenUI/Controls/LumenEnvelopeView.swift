import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// ADSR envelope editor rendered by `lumen_envelope_fragment`.
/// Drag the peak (attack), the decay point (decay + sustain) or the release
/// point (release + sustain). Attack, decay and release each get up to 28% of
/// the width, scaled by `maxAttack`, `maxDecay` and `maxRelease`; the sustain
/// plateau takes the rest. An optional playhead shows a playing note.
/// Usable directly from UIKit / AppKit, or through `LumenEnvelopeEditor` in SwiftUI.
public final class LumenEnvelopeView: LumenControlView {

    public var envelope = LumenEnvelope() {
        didSet {
            envelope = clamped(envelope)
            if envelope != oldValue { setNeedsRender() }
        }
    }

    public var maxAttack: Double = 2 { didSet { envelope = clamped(envelope); setNeedsRender() } }
    public var maxDecay: Double = 2 { didSet { envelope = clamped(envelope); setNeedsRender() } }
    public var maxRelease: Double = 4 { didSet { envelope = clamped(envelope); setNeedsRender() } }

    /// 0 = straight segments, 1 = strongly exponential.
    public var curvature: Double = 0.5 {
        didSet { if curvature != oldValue { setNeedsRender() } }
    }

    /// Double-tap / double-click target.
    public var defaultEnvelope: LumenEnvelope?

    /// Position of a playing note, or nil to hide the playhead.
    public var playhead: LumenEnvelope.Playhead? {
        didSet { if playhead != oldValue { setNeedsRender() } }
    }

    public var label: String = "Envelope" {
        didSet {
            #if canImport(UIKit)
            accessibilityLabel = label
            #endif
        }
    }

    public var onValueChange: ((LumenEnvelope) -> Void)?
    public var onEditingChanged: ((Bool) -> Void)?

    public private(set) var isTracking = false

    private static let minimumTime = 0.001
    private var draggedNode: Int?
    private var hoveredNode: Int? {
        didSet { if hoveredNode != oldValue { setNeedsRender() } }
    }

    public override var fragmentFunctionName: String { style.envelopeFragment }

    /// Node handle radius in points.
    public override var controlRadius: CGFloat {
        let short = min(bounds.width, bounds.height)
        return max(min(short * 0.045, 11), 6)
    }

    public override func normalizedValue() -> Float { Float(envelope.sustain) }

    // MARK: Init

    /// Only a drag of a handle; elsewhere the page scrolls.
    override func dragHold(at start: CGPoint) -> DragHold {
        isTracking || node(near: centeredYUp(start, flipped: true)) != nil ? .all : .none
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupInteraction()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupInteraction()
    }

    // MARK: Model

    private func clamped(_ e: LumenEnvelope) -> LumenEnvelope {
        var e = e
        e.attack = min(max(e.attack, Self.minimumTime), maxAttack)
        e.decay = min(max(e.decay, Self.minimumTime), maxDecay)
        e.release = min(max(e.release, Self.minimumTime), maxRelease)
        e.sustain = min(max(e.sustain, 0), 1)
        return e
    }

    private func setEnvelopeFromUser(_ newValue: LumenEnvelope) {
        let old = envelope
        envelope = newValue
        if envelope != old { onValueChange?(envelope) }
    }

    // MARK: Geometry (points, centered, y up)

    private struct Geometry {
        var left: CGFloat
        var bottom: CGFloat
        var right: CGFloat
        var top: CGFloat
        var segment: CGFloat
        var nodes: [CGPoint]

        var height: CGFloat { top - bottom }
    }

    private func geometry() -> Geometry {
        let pad = controlRadius + 3
        let left = -bounds.width * 0.5 + pad
        let right = bounds.width * 0.5 - pad
        let bottom = -bounds.height * 0.5 + pad
        let top = bounds.height * 0.5 - pad
        let segment = max(right - left, 1) * 0.28

        let xPeak = left + CGFloat(envelope.attack / maxAttack) * segment
        let xDecay = xPeak + CGFloat(envelope.decay / maxDecay) * segment
        let xRelease = right - CGFloat(envelope.release / maxRelease) * segment
        let ySustain = bottom + CGFloat(envelope.sustain) * (top - bottom)

        return Geometry(left: left, bottom: bottom, right: right, top: top, segment: segment,
                        nodes: [CGPoint(x: left, y: bottom),
                                CGPoint(x: xPeak, y: top),
                                CGPoint(x: xDecay, y: ySustain),
                                CGPoint(x: xRelease, y: ySustain),
                                CGPoint(x: right, y: bottom)])
    }

    private var attackExponent: Double { 1 + curvature * 1.5 }
    private var fallExponent: Double { 1 + curvature * 3 }

    /// Point on the curve for a stage at progress t (0...1).
    private func curvePoint(_ stage: LumenEnvelope.Stage, _ t: Double, _ g: Geometry) -> CGPoint {
        let t = min(max(t, 0), 1)
        let n = g.nodes
        switch stage {
        case .attack:
            let level = 1 - pow(1 - t, attackExponent)
            return CGPoint(x: n[0].x + CGFloat(t) * (n[1].x - n[0].x),
                           y: g.bottom + CGFloat(level) * g.height)
        case .decay:
            let level = pow(1 - t, fallExponent)
            return CGPoint(x: n[1].x + CGFloat(t) * (n[2].x - n[1].x),
                           y: n[2].y + CGFloat(level) * (g.top - n[2].y))
        case .sustain:
            return CGPoint(x: n[2].x + CGFloat(t) * (n[3].x - n[2].x), y: n[2].y)
        case .release:
            let level = pow(1 - t, fallExponent)
            return CGPoint(x: n[3].x + CGFloat(t) * (n[4].x - n[3].x),
                           y: g.bottom + CGFloat(level) * (n[3].y - g.bottom))
        }
    }

    private func curvePolyline(_ g: Geometry) -> [SIMD2<Float>] {
        var points: [CGPoint] = []
        for i in 0...14 { points.append(curvePoint(.attack, Double(i) / 14, g)) }
        for i in 1...18 { points.append(curvePoint(.decay, Double(i) / 18, g)) }
        for i in 0...18 { points.append(curvePoint(.release, Double(i) / 18, g)) }
        return points.map { SIMD2<Float>(Float($0.x), Float($0.y)) }
    }

    // MARK: Interaction

    private func centeredYUp(_ point: CGPoint, flipped: Bool) -> CGPoint {
        let y = flipped ? bounds.height - point.y : point.y
        return CGPoint(x: point.x - bounds.width * 0.5, y: y - bounds.height * 0.5)
    }

    private func node(near p: CGPoint) -> Int? {
        let g = geometry()
        let reach = max(controlRadius * 2.6, 22)
        var best: Int?
        var bestDistance = reach
        for index in 1...3 {
            let distance = hypot(p.x - g.nodes[index].x, p.y - g.nodes[index].y)
            if distance <= bestDistance {
                bestDistance = distance
                best = index
            }
        }
        return best
    }

    private func beginDrag(at p: CGPoint) {
        guard isEnabled, let index = node(near: p) else { return }
        draggedNode = index
        isTracking = true
        pressedTarget = 1
        onEditingChanged?(true)
        setNeedsRender()
    }

    private func drag(to p: CGPoint) {
        guard let index = draggedNode else { return }
        let g = geometry()
        var e = envelope
        func fraction(_ v: CGFloat) -> Double { Double(min(max(v, 0), 1)) }
        let level = fraction((p.y - g.bottom) / max(g.height, 1))

        switch index {
        case 1:
            e.attack = fraction((p.x - g.left) / g.segment) * maxAttack
        case 2:
            e.decay = fraction((p.x - g.nodes[1].x) / g.segment) * maxDecay
            e.sustain = level
        case 3:
            e.release = fraction((g.right - p.x) / g.segment) * maxRelease
            e.sustain = level
        default:
            break
        }
        setEnvelopeFromUser(e)
    }

    private func endDrag() {
        guard isTracking else { return }
        isTracking = false
        draggedNode = nil
        pressedTarget = 0
        onEditingChanged?(false)
        setNeedsRender()
    }

    private func resetToDefault() {
        guard isEnabled, let defaultEnvelope else { return }
        setEnvelopeFromUser(defaultEnvelope)
    }

    private func adjust(_ parameter: WritableKeyPath<LumenEnvelope, Double>, up: Bool) {
        var e = envelope
        if parameter == \LumenEnvelope.sustain {
            e.sustain += up ? 0.05 : -0.05
        } else {
            e[keyPath: parameter] *= up ? 1.25 : 0.8
        }
        setEnvelopeFromUser(e)
    }

    private static func format(_ seconds: Double) -> String {
        seconds < 1 ? "\(Int((seconds * 1000).rounded())) ms" : String(format: "%.2f s", seconds)
    }

    private var accessibilityDescription: String {
        "Attack \(Self.format(envelope.attack)), decay \(Self.format(envelope.decay)), "
        + "sustain \(Int((envelope.sustain * 100).rounded()))%, release \(Self.format(envelope.release))"
    }

    private var adjustableParameters: [(String, WritableKeyPath<LumenEnvelope, Double>)] {
        [("attack", \.attack), ("decay", \.decay), ("sustain", \.sustain), ("release", \.release)]
    }

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)

        let g = geometry()
        let curve = curvePolyline(g)
        let n = g.nodes.map { SIMD2<Float>(Float($0.x), Float($0.y)) }

        var head = SIMD2<Float>(0, 0)
        if let playhead {
            let point = curvePoint(playhead.stage, playhead.progress, g)
            head = SIMD2<Float>(Float(point.x), Float(point.y))
        }

        var info = LUEnvelopeInfo(
            area: SIMD4<Float>(Float(g.left), Float(g.bottom), Float(g.right), Float(g.top)),
            nodes: (n[0], n[1], n[2], n[3], n[4]),
            playhead: head,
            pointCount: Int32(curve.count),
            activeNode: Int32(draggedNode ?? hoveredNode ?? -1),
            showPlayhead: playhead == nil ? 0 : 1,
            padding: 0
        )
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUEnvelopeInfo>.stride, index: 1)
        encoder.setFragmentBytes(curve, length: MemoryLayout<SIMD2<Float>>.stride * curve.count, index: 2)
    }

    // MARK: - UIKit

    #if canImport(UIKit)
    private func setupInteraction() {
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:))))
        isMultipleTouchEnabled = false
        isAccessibilityElement = true
        accessibilityLabel = label
        accessibilityCustomActions = adjustableParameters.flatMap { name, keyPath in
            [UIAccessibilityCustomAction(name: "Increase \(name)") { [weak self] _ in
                self?.adjust(keyPath, up: true)
                return true
             },
             UIAccessibilityCustomAction(name: "Decrease \(name)") { [weak self] _ in
                self?.adjust(keyPath, up: false)
                return true
             }]
        }
    }

    private func point(_ touch: UITouch) -> CGPoint {
        centeredYUp(touch.location(in: self), flipped: true)
    }

    @objc private func handleHover(_ gesture: UIHoverGestureRecognizer) {
        switch gesture.state {
        case .began, .changed:
            hoverTarget = 1
            hoveredNode = node(near: centeredYUp(gesture.location(in: self), flipped: true))
        default:
            hoverTarget = 0
            hoveredNode = nil
        }
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        guard let touch = touches.first else { return }
        if touch.tapCount == 2 {
            resetToDefault()
            return
        }
        beginDrag(at: point(touch))
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        guard let touch = touches.first else { return }
        drag(to: point(touch))
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        endDrag()
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        endDrag()
    }

    public override var accessibilityValue: String? {
        get { accessibilityDescription }
        set { super.accessibilityValue = newValue }
    }

    // MARK: - AppKit

    #else
    private var hoverArea: NSTrackingArea?

    private func setupInteraction() {}

    private func point(_ event: NSEvent) -> CGPoint {
        centeredYUp(convert(event.locationInWindow, from: nil), flipped: isFlipped)
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            resetToDefault()
            return
        }
        beginDrag(at: point(event))
    }

    public override func mouseDragged(with event: NSEvent) {
        drag(to: point(event))
    }

    public override func mouseUp(with event: NSEvent) {
        endDrag()
    }

    public override func mouseMoved(with event: NSEvent) {
        hoveredNode = node(near: point(event))
    }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow, .inVisibleRect],
                                  owner: self,
                                  userInfo: nil)
        addTrackingArea(area)
        hoverArea = area
    }

    public override func mouseEntered(with event: NSEvent) { hoverTarget = 1 }

    public override func mouseExited(with event: NSEvent) {
        hoverTarget = 0
        hoveredNode = nil
    }

    public override func isAccessibilityElement() -> Bool { true }
    public override func accessibilityRole() -> NSAccessibility.Role? { .group }
    public override func accessibilityLabel() -> String? { label }
    public override func accessibilityValueDescription() -> String? { accessibilityDescription }

    public override func accessibilityCustomActions() -> [NSAccessibilityCustomAction]? {
        adjustableParameters.flatMap { name, keyPath in
            [NSAccessibilityCustomAction(name: "Increase \(name)") { [weak self] in
                self?.adjust(keyPath, up: true)
                return true
             },
             NSAccessibilityCustomAction(name: "Decrease \(name)") { [weak self] in
                self?.adjust(keyPath, up: false)
                return true
             }]
        }
    }
    #endif
}
