import Foundation
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// On/off control rendered by `lumen_toggle_fragment` (pill) or
/// `lumen_stomp_fragment` (stomp button with LED).
/// Usable directly from UIKit / AppKit, or through `LumenToggle` and
/// `LumenStompButton` in SwiftUI.
public final class LumenSwitchView: LumenControlView {

    public enum Variant {
        /// Pill toggle: tap to flip, or swipe toward on / off.
        case pill
        /// Round foot-switch style button with an LED above it.
        case stomp
    }

    public enum Behavior {
        /// Each press flips the state.
        case latching
        /// On only while held.
        case momentary
    }

    public var variant: Variant = .pill {
        didSet { if variant != oldValue { setNeedsRender() } }
    }

    public var behavior: Behavior = .latching

    public var isOn: Bool = false {
        didSet { if isOn != oldValue { setNeedsRender() } }
    }

    public var label: String = "Switch" {
        didSet {
            #if canImport(UIKit)
            accessibilityLabel = label
            #endif
        }
    }

    public var onChange: ((Bool) -> Void)?

    /// Animated 0...1 version of `isOn`, sent to the shader.
    public private(set) var onAmount: Float = 0
    private var lastTime: CFTimeInterval = 0
    private var pressStart: CGPoint = .zero
    public private(set) var isTracking = false

    public override var fragmentFunctionName: String {
        variant == .stomp ? style.stompFragment : style.toggleFragment
    }

    public override func normalizedValue() -> Float { onAmount }

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let target: Float = isOn ? 1 : 0

        if reduceMotion {
            onAmount = target
            lastTime = 0
            return base
        }

        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time
        let speed: Double = variant == .stomp ? 22 : 14
        onAmount += (target - onAmount) * Float(1 - exp(-dt * speed))

        if abs(target - onAmount) < 0.002 {
            onAmount = target
            lastTime = 0
            return base
        }
        return true
    }

    // MARK: Init

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupInteraction()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupInteraction()
    }

    // MARK: State

    private func setOnFromUser(_ newValue: Bool) {
        guard newValue != isOn else { return }
        isOn = newValue
        onChange?(isOn)
    }

    private func beginPress(at point: CGPoint) {
        guard isEnabled else { return }
        isTracking = true
        pressStart = point
        pressedTarget = 1
        if behavior == .momentary { setOnFromUser(true) }
    }

    /// `inside`: the press ended over the control.
    private func endPress(at point: CGPoint, inside: Bool) {
        guard isTracking else { return }
        isTracking = false
        pressedTarget = 0

        if behavior == .momentary {
            setOnFromUser(false)
            return
        }
        guard inside else { return }

        let dx = point.x - pressStart.x
        if variant == .pill && abs(dx) > 8 {
            setOnFromUser(dx > 0)
        } else {
            setOnFromUser(!isOn)
        }
    }

    private func cancelPress() {
        guard isTracking else { return }
        isTracking = false
        pressedTarget = 0
        if behavior == .momentary { setOnFromUser(false) }
    }

    /// Accessibility / keyboard activation.
    private func activate() {
        guard isEnabled else { return }
        if behavior == .momentary {
            setOnFromUser(true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                self?.setOnFromUser(false)
            }
        } else {
            setOnFromUser(!isOn)
        }
    }

    // MARK: - UIKit

    #if canImport(UIKit)
    private func setupInteraction() {
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:))))
        isAccessibilityElement = true
        accessibilityLabel = label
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
        beginPress(at: touch.location(in: self))
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        guard let touch = touches.first else { return }
        let point = touch.location(in: self)
        endPress(at: point, inside: bounds.insetBy(dx: -20, dy: -20).contains(point))
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        cancelPress()
    }

    public override var accessibilityTraits: UIAccessibilityTraits {
        get { behavior == .latching ? [.button, .toggleButton] : .button }
        set { super.accessibilityTraits = newValue }
    }

    public override var accessibilityValue: String? {
        get { behavior == .latching ? (isOn ? "On" : "Off") : nil }
        set { super.accessibilityValue = newValue }
    }

    public override func accessibilityActivate() -> Bool {
        activate()
        return true
    }

    // MARK: - AppKit

    #else
    private var hoverArea: NSTrackingArea?

    private func setupInteraction() {}

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseDown(with event: NSEvent) {
        beginPress(at: convert(event.locationInWindow, from: nil))
    }

    public override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        endPress(at: point, inside: bounds.insetBy(dx: -20, dy: -20).contains(point))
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

    public override func accessibilityRole() -> NSAccessibility.Role? {
        behavior == .latching ? .checkBox : .button
    }

    public override func accessibilityLabel() -> String? { label }

    public override func accessibilityValue() -> Any? {
        behavior == .latching ? NSNumber(value: isOn ? 1 : 0) : nil
    }

    public override func accessibilityPerformPress() -> Bool {
        activate()
        return true
    }
    #endif
}
