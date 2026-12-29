import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// −/+ stepper drawn by a Metal shader. The value rolls like an odometer,
/// holding a button repeats with acceleration, and pressing at a limit
/// nudges the value instead of doing nothing.
///
/// Steps land on the grid `range.lowerBound + n * step`.
public final class LumenStepperView: LumenControlView {

    public var range: ClosedRange<Double> = 0...10 {
        didSet {
            guard range != oldValue else { return }
            value = clamp(value)
            setNeedsRender()
            updateAccessibility()
        }
    }

    public var step: Double = 1 {
        didSet { if step <= 0 { step = oldValue } }
    }

    public var value: Double = 0 {
        didSet {
            value = clamp(value)
            guard value != oldValue else { return }
            startRoll(from: oldValue)
            updateAccessibility()
            setNeedsRender()
        }
    }

    /// Text for a value. Default: as many decimals as `step` has (up to 3).
    public var formatter: ((Double) -> String)? {
        didSet {
            guard text(for: value, using: oldValue) != text(for: value, using: formatter) else { return }
            setNeedsRender()
            updateAccessibility()
        }
    }

    public var label: String = "Stepper" {
        didSet { updateAccessibility() }
    }

    public var onValueChange: ((Double) -> Void)?
    /// True while a button is held (including auto-repeat).
    public var onEditingChanged: ((Bool) -> Void)?

    public private(set) var isTracking = false

    public override var isEnabled: Bool {
        didSet { if !isEnabled { endPress() } }
    }

    public override var fragmentFunctionName: String { style.stepperFragment }

    // MARK: State

    private var activeSide = 0
    private var hoverSide = 0 {
        didSet { if hoverSide != oldValue { setNeedsRender() } }
    }
    private var holdPending = false
    private var nextRepeat: CFTimeInterval = 0
    private var repeatCount = 0

    private var minusPressed: Float = 0
    private var plusPressed: Float = 0
    private var minusHover: Float = 0
    private var plusHover: Float = 0
    private var minusEnabled: Float = 1
    private var plusEnabled: Float = 1

    private var roll: Double = 1
    private var rollDirection: Double = 1
    private var rollPending = false
    private var rollStart: CFTimeInterval = 0

    private var bumpPending = false
    private var bumpSide = 0
    private var bumpStart: CFTimeInterval?
    private var bump: CGFloat = 0

    private var lastTime: CFTimeInterval = 0
    private var scrollAccumulator: CGFloat = 0

    private var currentMask = LumenTextMask()
    private var previousMask = LumenTextMask()
    private var previousText = ""

    // MARK: Init

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupInteraction()
        updateAccessibility()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupInteraction()
        updateAccessibility()
    }

    // MARK: Values

    private func clamp(_ v: Double) -> Double {
        min(max(v, range.lowerBound), range.upperBound)
    }

    private var canDecrement: Bool { value > range.lowerBound + step * 1e-6 }
    private var canIncrement: Bool { value < range.upperBound - step * 1e-6 }

    /// Steps down once, like a tap on −. Calls `onValueChange`.
    public func decrement() { stepBy(-1) }

    /// Steps up once, like a tap on +. Calls `onValueChange`.
    public func increment() { stepBy(1) }

    @discardableResult
    private func stepBy(_ side: Int) -> Bool {
        let lower = range.lowerBound
        let index = ((value - lower) / step).rounded() + Double(side)
        // Round away binary noise such as 0.30000000000000004.
        let target = clamp(((lower + index * step) * 1e9).rounded() / 1e9)
        guard target != value else {
            bumpSide = side
            bumpPending = true
            setNeedsRender()
            return false
        }
        value = target
        onValueChange?(value)
        return true
    }

    private func text(for v: Double, using formatter: ((Double) -> String)?) -> String {
        if let formatter { return formatter(v) }
        var decimals = 0
        var s = step
        while decimals < 3 && abs(s - s.rounded()) > 1e-9 {
            s *= 10
            decimals += 1
        }
        return String(format: "%.\(decimals)f", v)
    }

    private func startRoll(from oldValue: Double) {
        rollDirection = value > oldValue ? 1 : -1
        let shown = currentMask      // keeps the old value's texture
        currentMask = previousMask
        previousMask = shown
        previousText = text(for: oldValue, using: formatter)
        if reduceMotion {
            roll = 1
        } else {
            roll = 0
            rollPending = true
        }
    }

    // MARK: Pressing

    private var buttonWidth: CGFloat { min(bounds.height, bounds.width * 0.34) }

    /// -1 for the minus button, +1 for plus, 0 for the value.
    private func side(atX x: CGFloat) -> Int {
        if x < buttonWidth { return -1 }
        if x > bounds.width - buttonWidth { return 1 }
        return 0
    }

    private func beginPress(_ side: Int) {
        guard isEnabled, side != 0 else { return }
        activeSide = side
        holdPending = true
        repeatCount = 0
        isTracking = true
        onEditingChanged?(true)
        stepBy(side)
        setNeedsRender()
    }

    private func endPress() {
        guard activeSide != 0 else { return }
        activeSide = 0
        holdPending = false
        isTracking = false
        onEditingChanged?(false)
        setNeedsRender()
    }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        var moving = false

        // Auto-repeat: first after 0.45 s, then faster and faster.
        if activeSide != 0 {
            if holdPending {
                holdPending = false
                nextRepeat = time + 0.45
            } else if time >= nextRepeat {
                if stepBy(activeSide) {
                    repeatCount += 1
                    nextRepeat = time + max(0.035, 0.13 * pow(0.86, Double(repeatCount)))
                } else {
                    nextRepeat = time + 0.4   // at the limit: bump now and then, not every frame
                }
            }
            moving = true
        }

        if rollPending {
            rollPending = false
            rollStart = time
        }
        if roll < 1 {
            // A faster roll while auto-repeating keeps up with the values.
            let duration = repeatCount > 2 ? 0.09 : 0.22
            roll = min((time - rollStart) / duration, 1)
            moving = moving || roll < 1
        }

        if bumpPending {
            bumpPending = false
            bumpStart = reduceMotion ? nil : time
        }
        if let start = bumpStart {
            let t = time - start
            if t > 0.4 {
                bumpStart = nil
                bump = 0
            } else {
                bump = CGFloat(Double(bumpSide) * sin(t * 2 * .pi * 8) * 3 * exp(-t * 11))
                moving = true
            }
        }

        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time

        func approach(_ v: inout Float, _ target: Float, rate: Double) -> Bool {
            if reduceMotion {
                v = target
                return false
            }
            v += (target - v) * Float(1 - exp(-dt * rate))
            if abs(target - v) < 0.002 {
                v = target
                return false
            }
            return true
        }
        moving = approach(&minusPressed, activeSide == -1 ? 1 : 0, rate: 30) || moving
        moving = approach(&plusPressed, activeSide == 1 ? 1 : 0, rate: 30) || moving
        moving = approach(&minusHover, hoverSide == -1 ? 1 : 0, rate: 16) || moving
        moving = approach(&plusHover, hoverSide == 1 ? 1 : 0, rate: 16) || moving
        moving = approach(&minusEnabled, canDecrement ? 1 : 0, rate: 12) || moving
        moving = approach(&plusEnabled, canIncrement ? 1 : 0, rate: 12) || moving

        if !moving { lastTime = 0 }
        return base || moving
    }

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)

        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        let fontSize = min(max(bounds.height * 0.42, 9), 17)
        currentMask.update(text: text(for: value, using: formatter), fontSize: fontSize, scale: scale)
        previousMask.update(text: previousText, fontSize: fontSize, scale: scale)

        // Ease out with a hint of overshoot.
        let t = roll
        let eased = 1 + 2.2 * pow(t - 1, 3) + 1.2 * pow(t - 1, 2)
        let distance = Float(bounds.height * 0.55)
        let direction = Float(rollDirection)

        var currentRect = currentMask.centeredRect
        currentRect.y -= direction * Float(1 - eased) * distance
        var previousRect = previousMask.centeredRect
        previousRect.y += direction * Float(eased) * distance

        let hasCurrent = currentMask.texture != nil
        let hasPrevious = previousMask.texture != nil && !previousText.isEmpty

        var info = LUStepperInfo(
            currentRect: currentRect,
            previousRect: previousRect,
            roll: Float(min(max(t * 1.6, 0), 1)),
            direction: direction,
            minusPressed: minusPressed,
            plusPressed: plusPressed,
            minusHover: minusHover,
            plusHover: plusHover,
            minusEnabled: minusEnabled,
            plusEnabled: plusEnabled,
            buttonWidth: Float(buttonWidth),
            bump: Float(bump),
            hasCurrent: hasCurrent ? 1 : 0,
            hasPrevious: hasPrevious ? 1 : 0
        )
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUStepperInfo>.stride, index: 1)
        encoder.setFragmentTexture(hasCurrent ? currentMask.texture : LumenTextMask.empty, index: 0)
        encoder.setFragmentTexture(hasPrevious ? previousMask.texture : LumenTextMask.empty, index: 1)
    }

    #if canImport(UIKit)
    public override var intrinsicContentSize: CGSize { CGSize(width: 128, height: 40) }
    #else
    public override var intrinsicContentSize: NSSize { NSSize(width: 128, height: 40) }
    #endif

    // MARK: Accessibility

    private var accessibilityText: String { text(for: value, using: formatter) }

    private func updateAccessibility() {
        #if canImport(UIKit)
        accessibilityValue = accessibilityText
        #else
        setAccessibilityValue(accessibilityText)
        #endif
    }
}

// MARK: - Platform

#if canImport(UIKit)
extension LumenStepperView {

    private func setupInteraction() {
        isAccessibilityElement = true
        isMultipleTouchEnabled = false
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:))))
    }

    @objc private func handleHover(_ recognizer: UIHoverGestureRecognizer) {
        switch recognizer.state {
        case .began, .changed: hoverSide = side(atX: recognizer.location(in: self).x)
        default: hoverSide = 0
        }
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        beginPress(side(atX: touch.location(in: self).x))
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard activeSide != 0, let touch = touches.first else { return }
        let point = touch.location(in: self)
        if side(atX: point.x) != activeSide || !bounds.insetBy(dx: -24, dy: -24).contains(point) {
            endPress()
        }
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        endPress()
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        endPress()
    }

    public override var accessibilityLabel: String? {
        get { label }
        set { super.accessibilityLabel = newValue }
    }

    public override var accessibilityTraits: UIAccessibilityTraits {
        get { .adjustable }
        set { super.accessibilityTraits = newValue }
    }

    public override func accessibilityIncrement() { increment() }
    public override func accessibilityDecrement() { decrement() }
}
#else
extension LumenStepperView {

    private func setupInteraction() {}

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    private func location(_ event: NSEvent) -> CGPoint {
        convert(event.locationInWindow, from: nil)
    }

    public override func mouseMoved(with event: NSEvent) { hoverSide = side(atX: location(event).x) }
    public override func mouseEntered(with event: NSEvent) { hoverSide = side(atX: location(event).x) }
    public override func mouseExited(with event: NSEvent) { hoverSide = 0 }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseDown(with event: NSEvent) {
        beginPress(side(atX: location(event).x))
    }

    public override func mouseDragged(with event: NSEvent) {
        guard activeSide != 0 else { return }
        let point = location(event)
        if side(atX: point.x) != activeSide || !bounds.insetBy(dx: -24, dy: -24).contains(point) {
            endPress()
        }
    }

    public override func mouseUp(with event: NSEvent) {
        endPress()
    }

    /// One step per wheel notch, or per 14 points of trackpad scrolling.
    public override func scrollWheel(with event: NSEvent) {
        guard isEnabled, abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX) else { return }
        if !event.hasPreciseScrollingDeltas {
            if event.scrollingDeltaY > 0 { increment() } else if event.scrollingDeltaY < 0 { decrement() }
            return
        }
        if event.phase == .began { scrollAccumulator = 0 }
        scrollAccumulator += event.scrollingDeltaY
        while scrollAccumulator >= 14 {
            scrollAccumulator -= 14
            increment()
        }
        while scrollAccumulator <= -14 {
            scrollAccumulator += 14
            decrement()
        }
    }

    public override func isAccessibilityElement() -> Bool { true }
    public override func accessibilityRole() -> NSAccessibility.Role? { .incrementor }
    public override func accessibilityLabel() -> String? { label }

    public override func accessibilityPerformIncrement() -> Bool {
        increment()
        return true
    }

    public override func accessibilityPerformDecrement() -> Bool {
        decrement()
        return true
    }
}
#endif
