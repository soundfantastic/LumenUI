import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Two-dimensional pad rendered by `lumen_xypad_fragment`.
/// Touch or click anywhere to move the puck; it leaves a fading trail.
/// Double-tap / double-click returns to the default position, and with
/// `springsBack` the puck glides back there on release (joystick style).
/// Usable directly from UIKit / AppKit, or through `LumenXYPad` in SwiftUI.
public final class LumenXYPadView: LumenControlView {

    public var xRange: ClosedRange<Double> = 0...1 {
        didSet { x = clampX(x); setNeedsRender() }
    }

    public var yRange: ClosedRange<Double> = 0...1 {
        didSet { y = clampY(y); setNeedsRender() }
    }

    public var x: Double = 0.5 {
        didSet {
            x = clampX(x)
            if x != oldValue { positionChanged() }
        }
    }

    public var y: Double = 0.5 {
        didSet {
            y = clampY(y)
            if y != oldValue { positionChanged() }
        }
    }

    public var defaultX: Double?
    public var defaultY: Double?

    /// Glide back to (defaultX, defaultY) when released.
    public var springsBack = false

    /// Grid cells per axis (0 or 1 = no grid).
    public var gridDivisions: Int = 4 {
        didSet { if gridDivisions != oldValue { setNeedsRender() } }
    }

    public var showsTrail = true

    public var label: String = "XY pad" {
        didSet {
            #if canImport(UIKit)
            accessibilityLabel = label
            #endif
        }
    }

    public var onValueChange: ((Double, Double) -> Void)?
    public var onEditingChanged: ((Bool) -> Void)?

    public private(set) var isTracking = false

    private static let maxTrail = 32
    private var trail: [SIMD4<Float>] = []
    private var springing = false
    private var lastTime: CFTimeInterval = 0
    private var batching = false

    public override var fragmentFunctionName: String { style.xyPadFragment }

    /// Puck radius in points.
    public override var controlRadius: CGFloat {
        let short = min(bounds.width, bounds.height)
        return max(min(short * 0.07, 16, short * 0.25), 4)
    }

    public override func normalizedValue() -> Float { Float(normalizedX) }

    // MARK: Init

    override func dragHold(at start: CGPoint) -> DragHold { .all }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupInteraction()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupInteraction()
    }

    // MARK: Values

    private var xSpan: Double { xRange.upperBound - xRange.lowerBound }
    private var ySpan: Double { yRange.upperBound - yRange.lowerBound }

    private var normalizedX: Double { xSpan > 0 ? (x - xRange.lowerBound) / xSpan : 0 }
    private var normalizedY: Double { ySpan > 0 ? (y - yRange.lowerBound) / ySpan : 0 }

    private func clampX(_ v: Double) -> Double { min(max(v, xRange.lowerBound), xRange.upperBound) }
    private func clampY(_ v: Double) -> Double { min(max(v, yRange.lowerBound), yRange.upperBound) }

    /// Sets both coordinates with a single trail point and redraw.
    public func setPosition(x newX: Double, y newY: Double) {
        let oldX = x
        let oldY = y
        batching = true
        x = newX
        y = newY
        batching = false
        if x != oldX || y != oldY { positionChanged() }
    }

    private func positionChanged() {
        guard !batching else { return }
        if showsTrail && !reduceMotion {
            trail.append(SIMD4<Float>(Float(normalizedX), Float(normalizedY), 1, 0))
            if trail.count > Self.maxTrail { trail.removeFirst(trail.count - Self.maxTrail) }
        }
        setNeedsRender()
    }

    private func setPositionFromUser(_ newX: Double, _ newY: Double) {
        let oldX = x
        let oldY = y
        setPosition(x: newX, y: newY)
        if x != oldX || y != oldY { onValueChange?(x, y) }
    }

    /// Point in view coordinates (y up) -> values.
    private func setPositionFromUser(pointYUp point: CGPoint) {
        let r = controlRadius
        let innerX = max(bounds.width * 0.5 - 1 - r, 1)
        let innerY = max(bounds.height * 0.5 - 1 - r, 1)
        let nx = min(max((point.x - bounds.midX) / innerX * 0.5 + 0.5, 0), 1)
        let ny = min(max((point.y - bounds.height * 0.5) / innerY * 0.5 + 0.5, 0), 1)
        setPositionFromUser(xRange.lowerBound + Double(nx) * xSpan,
                            yRange.lowerBound + Double(ny) * ySpan)
    }

    private func beginTracking(at pointYUp: CGPoint) {
        guard isEnabled else { return }
        springing = false
        isTracking = true
        pressedTarget = 1
        onEditingChanged?(true)
        setPositionFromUser(pointYUp: pointYUp)
    }

    private func endTracking() {
        guard isTracking else { return }
        isTracking = false
        pressedTarget = 0
        onEditingChanged?(false)
        if springsBack && defaultX != nil && defaultY != nil {
            springing = true
            setNeedsRender()
        }
    }

    private func resetToDefault() {
        guard isEnabled else { return }
        setPositionFromUser(defaultX ?? x, defaultY ?? y)
    }

    private func stepX(_ direction: Double) {
        setPositionFromUser(x + direction * xSpan / 20, y)
    }

    private func stepY(_ direction: Double) {
        setPositionFromUser(x, y + direction * ySpan / 20)
    }

    private var accessibilityDescription: String {
        "X \(Int((normalizedX * 100).rounded()))%, Y \(Int((normalizedY * 100).rounded()))%"
    }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time
        var busy = false

        if springing, let dx = defaultX, let dy = defaultY {
            let k = reduceMotion ? 1 : 1 - exp(-dt * 12)
            setPositionFromUser(x + (dx - x) * k, y + (dy - y) * k)
            let closeX = abs(dx - x) <= max(xSpan * 0.001, 1e-9)
            let closeY = abs(dy - y) <= max(ySpan * 0.001, 1e-9)
            if closeX && closeY {
                setPositionFromUser(dx, dy)
                springing = false
            } else {
                busy = true
            }
        }

        if !trail.isEmpty {
            let decay = Float(dt * 2.5)
            for index in trail.indices { trail[index].z -= decay }
            trail.removeAll { $0.z <= 0 }
            busy = busy || !trail.isEmpty
        }

        if !busy { lastTime = 0 }
        return base || busy
    }

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)

        let divisions = gridDivisions >= 2 ? gridDivisions : 0
        var info = LUXYPadInfo(position: SIMD2<Float>(Float(normalizedX), Float(normalizedY)),
                               trailCount: Int32(trail.count),
                               gridDivisions: Int32(divisions))
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUXYPadInfo>.stride, index: 1)

        let points = trail.isEmpty ? [SIMD4<Float>(repeating: 0)] : trail
        encoder.setFragmentBytes(points, length: MemoryLayout<SIMD4<Float>>.stride * points.count, index: 2)
    }

    // MARK: - UIKit

    #if canImport(UIKit)
    private func setupInteraction() {
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:))))
        isMultipleTouchEnabled = false
        isAccessibilityElement = true
        accessibilityTraits = .adjustable
        accessibilityLabel = label
        accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: "Increase Y") { [weak self] _ in
                self?.stepY(1)
                return true
            },
            UIAccessibilityCustomAction(name: "Decrease Y") { [weak self] _ in
                self?.stepY(-1)
                return true
            }
        ]
    }

    private func yUp(_ touch: UITouch) -> CGPoint {
        let point = touch.location(in: self)
        return CGPoint(x: point.x, y: bounds.height - point.y)
    }

    @objc private func handleHover(_ gesture: UIHoverGestureRecognizer) {
        switch gesture.state {
        case .began, .changed: hoverTarget = 1
        default: hoverTarget = 0
        }
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        guard let touch = touches.first else { return }
        if touch.tapCount == 2 {
            resetToDefault()
            return
        }
        beginTracking(at: yUp(touch))
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        guard isTracking, let touch = touches.first else { return }
        setPositionFromUser(pointYUp: yUp(touch))
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        endTracking()
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        endTracking()
    }

    public override var accessibilityValue: String? {
        get { accessibilityDescription }
        set { super.accessibilityValue = newValue }
    }

    public override func accessibilityIncrement() { stepX(1) }
    public override func accessibilityDecrement() { stepX(-1) }

    // MARK: - AppKit

    #else
    private var hoverArea: NSTrackingArea?

    private func setupInteraction() {}

    private func yUp(_ event: NSEvent) -> CGPoint {
        let point = convert(event.locationInWindow, from: nil)
        return isFlipped ? CGPoint(x: point.x, y: bounds.height - point.y) : point
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            resetToDefault()
            return
        }
        beginTracking(at: yUp(event))
    }

    public override func mouseDragged(with event: NSEvent) {
        guard isTracking else { return }
        setPositionFromUser(pointYUp: yUp(event))
    }

    public override func mouseUp(with event: NSEvent) {
        endTracking()
    }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                  owner: self,
                                  userInfo: nil)
        addTrackingArea(area)
        hoverArea = area
    }

    public override func mouseEntered(with event: NSEvent) { hoverTarget = 1 }
    public override func mouseExited(with event: NSEvent) { hoverTarget = 0 }

    public override func isAccessibilityElement() -> Bool { true }
    public override func accessibilityRole() -> NSAccessibility.Role? { .slider }
    public override func accessibilityLabel() -> String? { label }
    public override func accessibilityValue() -> Any? { NSNumber(value: x) }
    public override func accessibilityValueDescription() -> String? { accessibilityDescription }

    public override func accessibilityPerformIncrement() -> Bool {
        stepX(1)
        return true
    }

    public override func accessibilityPerformDecrement() -> Bool {
        stepX(-1)
        return true
    }
    #endif
}
