import Foundation
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Vertical pitch / mod wheel rendered by `lumen_wheel_fragment`.
/// Drag up or down to roll the cylinder. In `.pitchBend` mode it springs
/// back to the middle of the range on release; in `.modulation` mode it stays.
/// Usable directly from UIKit / AppKit, or through `LumenWheel` in SwiftUI.
public final class LumenWheelView: LumenControlView {

    public enum Mode {
        /// Springs back to the center of the range on release.
        case pitchBend
        /// Stays where it is left.
        case modulation
    }

    public var mode: Mode = .modulation {
        didSet { if mode != oldValue { setNeedsRender() } }
    }

    public var range: ClosedRange<Double> = 0...1 {
        didSet {
            guard range != oldValue else { return }
            value = clamp(value)
            setNeedsRender()
        }
    }

    public var value: Double = 0 {
        didSet {
            value = clamp(value)
            if value != oldValue { setNeedsRender() }
        }
    }

    /// Double-tap target in `.modulation` mode.
    public var defaultValue: Double?

    /// Points of vertical drag for the full range.
    public var sensitivity: Double = 160

    public var label: String = "Wheel" {
        didSet {
            #if canImport(UIKit)
            accessibilityLabel = label
            #endif
        }
    }

    public var onValueChange: ((Double) -> Void)?
    public var onEditingChanged: ((Bool) -> Void)?

    public private(set) var isTracking = false

    private var dragStartY: CGFloat = 0
    private var dragStartValue: Double = 0
    private var springing = false
    private var lastTime: CFTimeInterval = 0

    public override var fragmentFunctionName: String { style.wheelFragment }

    public override func normalizedValue() -> Float {
        guard span > 0 else { return 0 }
        return Float((value - range.lowerBound) / span)
    }

    /// One center detent mark in pitch-bend mode.
    public override var tickCount: Int { mode == .pitchBend ? 1 : 0 }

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

    private var span: Double { range.upperBound - range.lowerBound }
    private var centerValue: Double { range.lowerBound + span * 0.5 }

    private func clamp(_ v: Double) -> Double {
        min(max(v, range.lowerBound), range.upperBound)
    }

    private func setValueFromUser(_ newValue: Double) {
        let old = value
        value = newValue
        if value != old { onValueChange?(value) }
    }

    private func beginTracking(atYUp y: CGFloat) {
        guard isEnabled else { return }
        springing = false
        isTracking = true
        dragStartY = y
        dragStartValue = value
        pressedTarget = 1
        onEditingChanged?(true)
    }

    private func drag(toYUp y: CGFloat) {
        guard isTracking else { return }
        setValueFromUser(dragStartValue + Double(y - dragStartY) / sensitivity * span)
    }

    private func endTracking() {
        guard isTracking else { return }
        isTracking = false
        pressedTarget = 0
        onEditingChanged?(false)
        if mode == .pitchBend {
            springing = true
            setNeedsRender()
        }
    }

    private func resetToDefault() {
        guard isEnabled else { return }
        switch mode {
        case .pitchBend: setValueFromUser(centerValue)
        case .modulation: if let defaultValue { setValueFromUser(defaultValue) }
        }
    }

    private func step(_ direction: Double) {
        setValueFromUser(value + direction * span / 20)
    }

    private var accessibilityPercent: String {
        "\(Int((normalizedValue() * 100).rounded()))%"
    }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        guard springing else {
            lastTime = 0
            return base
        }

        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time

        let k = reduceMotion ? 1 : 1 - exp(-dt * 14)
        setValueFromUser(value + (centerValue - value) * k)

        if abs(centerValue - value) <= max(span * 0.001, 1e-9) {
            setValueFromUser(centerValue)
            springing = false
            lastTime = 0
            return base
        }
        return true
    }

    // MARK: - UIKit

    #if canImport(UIKit)
    private func setupInteraction() {
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:))))
        isMultipleTouchEnabled = false
        isAccessibilityElement = true
        accessibilityTraits = .adjustable
        accessibilityLabel = label
    }

    private func yUp(_ touch: UITouch) -> CGFloat {
        bounds.height - touch.location(in: self).y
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
        beginTracking(atYUp: yUp(touch))
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        guard let touch = touches.first else { return }
        drag(toYUp: yUp(touch))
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
        get { accessibilityPercent }
        set { super.accessibilityValue = newValue }
    }

    public override func accessibilityIncrement() { step(1) }
    public override func accessibilityDecrement() { step(-1) }

    // MARK: - AppKit

    #else
    private var hoverArea: NSTrackingArea?

    private func setupInteraction() {}

    private func yUp(_ event: NSEvent) -> CGFloat {
        let point = convert(event.locationInWindow, from: nil)
        return isFlipped ? bounds.height - point.y : point.y
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            resetToDefault()
            return
        }
        beginTracking(atYUp: yUp(event))
    }

    public override func mouseDragged(with event: NSEvent) {
        drag(toYUp: yUp(event))
    }

    public override func mouseUp(with event: NSEvent) {
        endTracking()
    }

    public override func scrollWheel(with event: NSEvent) {
        guard isEnabled, mode == .modulation else { return }
        let factor = event.hasPreciseScrollingDeltas ? 0.002 : 0.02
        setValueFromUser(value + Double(event.scrollingDeltaY) * span * factor)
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
    public override func accessibilityValue() -> Any? { NSNumber(value: value) }
    public override func accessibilityMinValue() -> Any? { NSNumber(value: range.lowerBound) }
    public override func accessibilityMaxValue() -> Any? { NSNumber(value: range.upperBound) }
    public override func accessibilityOrientation() -> NSAccessibilityOrientation { .vertical }

    public override func accessibilityPerformIncrement() -> Bool {
        step(1)
        return true
    }

    public override func accessibilityPerformDecrement() -> Bool {
        step(-1)
        return true
    }
    #endif
}
