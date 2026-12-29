import Foundation
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Linear slider rendered by `lumen_slider_fragment` / `lumen_slider_vertical_fragment`.
/// Tap or drag anywhere on the track to set the value, double-tap / double-click resets it.
/// Optional `steps` snap the value and draw tick marks.
/// Usable directly from UIKit / AppKit, or through `LumenSlider` in SwiftUI.
public final class LumenSliderView: LumenControlView {

    public enum Axis {
        case horizontal
        case vertical
    }

    public var axis: Axis = .horizontal {
        didSet { if axis != oldValue { setNeedsRender() } }
    }

    public var range: ClosedRange<Double> = 0...1 {
        didSet {
            guard range != oldValue else { return }
            value = quantize(value)
            setNeedsRender()
        }
    }

    public var value: Double = 0 {
        didSet {
            value = quantize(value)
            if value != oldValue { setNeedsRender() }
        }
    }

    /// Number of detent positions (2 or more). nil = continuous.
    public var steps: Int? {
        didSet {
            guard steps != oldValue else { return }
            value = quantize(value)
            setNeedsRender()
        }
    }

    public var defaultValue: Double?

    public var label: String = "Slider" {
        didSet {
            #if canImport(UIKit)
            accessibilityLabel = label
            #endif
        }
    }

    public var onValueChange: ((Double) -> Void)?
    public var onEditingChanged: ((Bool) -> Void)?

    public private(set) var isTracking = false

    public override var isEnabled: Bool {
        didSet { if !isEnabled { endTracking() } }
    }

    public override var fragmentFunctionName: String {
        axis == .vertical ? style.verticalSliderFragment : style.sliderFragment
    }

    public override func normalizedValue() -> Float {
        guard span > 0 else { return 0 }
        return Float((value - range.lowerBound) / span)
    }

    /// Thumb radius in points.
    public override var controlRadius: CGFloat {
        let short = axis == .horizontal ? bounds.height : bounds.width
        let long = axis == .horizontal ? bounds.width : bounds.height
        return max(min(short * 0.4, 16, long * 0.25), 1)
    }

    public override var tickCount: Int { stepCount ?? 0 }

    // MARK: Init

    override func dragHold(at start: CGPoint) -> DragHold { axis == .vertical ? .all : .horizontal }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupInteraction()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupInteraction()
    }

    // MARK: Value handling

    private var span: Double { range.upperBound - range.lowerBound }

    private var stepCount: Int? {
        guard let steps, steps >= 2 else { return nil }
        return steps
    }

    private var stepSize: Double {
        if let stepCount { return span / Double(stepCount - 1) }
        return span / 20
    }

    private func clamp(_ v: Double) -> Double {
        min(max(v, range.lowerBound), range.upperBound)
    }

    private func quantize(_ v: Double) -> Double {
        let clamped = clamp(v)
        guard let stepCount, span > 0 else { return clamped }
        let last = Double(stepCount - 1)
        let t = ((clamped - range.lowerBound) / span * last).rounded() / last
        return range.lowerBound + t * span
    }

    private func setValueFromUser(_ newValue: Double) {
        let old = value
        value = newValue
        if value != old { onValueChange?(value) }
    }

    /// Value under a point in view coordinates.
    private func value(at point: CGPoint) -> Double {
        let r = controlRadius
        let t: CGFloat
        switch axis {
        case .horizontal:
            t = (point.x - r) / max(bounds.width - 2 * r, 1)
        case .vertical:
            #if canImport(UIKit)
            let yUp = bounds.height - point.y
            #else
            let yUp = isFlipped ? bounds.height - point.y : point.y
            #endif
            t = (yUp - r) / max(bounds.height - 2 * r, 1)
        }
        return range.lowerBound + Double(min(max(t, 0), 1)) * span
    }

    private func beginTracking() {
        guard !isTracking else { return }
        isTracking = true
        pressedTarget = 1
        onEditingChanged?(true)
    }

    private func endTracking() {
        guard isTracking else { return }
        isTracking = false
        pressedTarget = 0
        onEditingChanged?(false)
    }

    private func resetToDefault() {
        guard let defaultValue else { return }
        setValueFromUser(defaultValue)
    }

    private func step(_ direction: Double) {
        setValueFromUser(value + direction * stepSize)
    }

    private var accessibilityPercent: String {
        "\(Int((normalizedValue() * 100).rounded()))%"
    }

    // MARK: - UIKit

    #if canImport(UIKit)
    private func setupInteraction() {
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        addGestureRecognizer(pan)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tap.require(toFail: doubleTap)
        addGestureRecognizer(tap)

        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:))))

        isAccessibilityElement = true
        accessibilityTraits = .adjustable
        accessibilityLabel = label
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .began:
            guard isEnabled else { return }
            beginTracking()
            setValueFromUser(value(at: gesture.location(in: self)))
        case .changed:
            guard isTracking else { return }
            setValueFromUser(value(at: gesture.location(in: self)))
        default:
            endTracking()
        }
    }

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        guard isEnabled else { return }
        setValueFromUser(value(at: gesture.location(in: self)))
    }

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        guard isEnabled else { return }
        resetToDefault()
    }

    @objc private func handleHover(_ gesture: UIHoverGestureRecognizer) {
        switch gesture.state {
        case .began, .changed: hoverTarget = 1
        default: hoverTarget = 0
        }
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        if isEnabled { pressedTarget = 1 }
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        if !isTracking { pressedTarget = 0 }
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        if !isTracking { pressedTarget = 0 }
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

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        if event.clickCount == 2 {
            resetToDefault()
            return
        }
        beginTracking()
        setValueFromUser(value(at: convert(event.locationInWindow, from: nil)))
    }

    public override func mouseDragged(with event: NSEvent) {
        guard isTracking else { return }
        setValueFromUser(value(at: convert(event.locationInWindow, from: nil)))
    }

    public override func mouseUp(with event: NSEvent) {
        endTracking()
    }

    public override func scrollWheel(with event: NSEvent) {
        guard isEnabled else { return }
        if stepCount != nil && !event.hasPreciseScrollingDeltas {
            if event.scrollingDeltaY != 0 { step(event.scrollingDeltaY > 0 ? 1 : -1) }
            return
        }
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
    public override func accessibilityOrientation() -> NSAccessibilityOrientation {
        axis == .vertical ? .vertical : .horizontal
    }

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
