import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Two-thumb range slider rendered by `lumen_range_slider_fragment`.
/// Drag a thumb, drag the fill between them to move the whole range, or
/// tap the track outside the range to bring the nearest thumb there.
/// Optional steps (with ticks), a minimum distance between the thumbs and
/// value labels that follow the thumbs. VoiceOver sees two adjustable thumbs.
/// Usable directly from UIKit / AppKit, or through `LumenRangeSlider` in SwiftUI.
public final class LumenRangeSliderView: LumenControlView {

    public var range: ClosedRange<Double> = 0...1 {
        didSet {
            guard range != oldValue else { return }
            applyValues(lower: lowerValue, upper: upperValue, moving: nil)
            setNeedsRender()
        }
    }

    public private(set) var lowerValue: Double = 0.25
    public private(set) var upperValue: Double = 0.75

    /// Number of detent positions (2 or more). nil = continuous.
    public var steps: Int? {
        didSet {
            guard steps != oldValue else { return }
            applyValues(lower: lowerValue, upper: upperValue, moving: nil)
            setNeedsRender()
        }
    }

    /// Smallest allowed `upperValue - lowerValue`, in value units.
    public var minimumDistance: Double = 0

    public var defaultLower: Double?
    public var defaultUpper: Double?

    public var showsValueLabels = true {
        didSet { if showsValueLabels != oldValue { setNeedsRender() } }
    }

    /// Formats the value labels. nil = whole numbers for ranges of 10 or
    /// more, two decimals otherwise.
    public var valueFormatter: ((Double) -> String)? {
        didSet {
            guard format(lowerValue, using: oldValue) != format(lowerValue, using: valueFormatter)
                 || format(upperValue, using: oldValue) != format(upperValue, using: valueFormatter) else { return }
            setNeedsRender()
        }
    }

    public var label: String = "Range"

    public var onValueChange: ((Double, Double) -> Void)?
    public var onEditingChanged: ((Bool) -> Void)?

    public private(set) var isTracking = false

    private enum Thumb { case lower, upper }

    private enum Drag {
        case lower
        case upper
        case range(startLower: Double, startUpper: Double, startX: CGFloat)
        case undecided(startX: CGFloat)
    }

    private var drag: Drag?
    private var lowerPressed: Double = 0
    private var upperPressed: Double = 0
    private var rangePressed: Double = 0
    private var lastTime: CFTimeInterval = 0
    private let textMask = LumenTextMask()

    public override var fragmentFunctionName: String { style.rangeSliderFragment }

    public override var tickCount: Int { stepCount ?? 0 }

    // MARK: Init

    override func dragHold(at start: CGPoint) -> DragHold { .horizontal }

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

    private func normalized(_ v: Double) -> Double {
        span > 0 ? (v - range.lowerBound) / span : 0
    }

    /// Sets both values, keeping order, steps and the minimum distance.
    public func setValues(lower: Double, upper: Double) {
        applyValues(lower: lower, upper: upper, moving: nil)
    }

    @discardableResult
    private func applyValues(lower: Double, upper: Double, moving: Thumb?) -> Bool {
        var l = quantize(lower)
        var u = quantize(upper)
        if l > u { swap(&l, &u) }
        let gap = min(max(minimumDistance, 0), span)
        if u - l < gap {
            switch moving {
            case .lower: l = max(range.lowerBound, u - gap)
            case .upper: u = min(range.upperBound, l + gap)
            case nil:
                u = min(range.upperBound, l + gap)
                l = max(range.lowerBound, u - gap)
            }
        }
        let changed = l != lowerValue || u != upperValue
        lowerValue = l
        upperValue = u
        if changed {
            setNeedsRender()
            updateAccessibilityElements()
        }
        return changed
    }

    private func setValuesFromUser(lower: Double, upper: Double, moving: Thumb?) {
        if applyValues(lower: lower, upper: upper, moving: moving) {
            onValueChange?(lowerValue, upperValue)
        }
    }

    // MARK: Layout

    private var fontSize: CGFloat { min(max(bounds.height * 0.22, 10), 14) }
    private var labelHeight: CGFloat { showsValueLabels ? fontSize * 1.5 + 2 : 0 }
    private var trackAreaHeight: CGFloat { max(bounds.height - labelHeight, 4) }

    private var thumbRadius: CGFloat {
        max(min(trackAreaHeight * 0.4, 16, bounds.width * 0.1), 4)
    }

    /// Thumb center x in view coordinates (origin left).
    private func thumbX(_ value: Double) -> CGFloat {
        let r = thumbRadius
        return r + CGFloat(normalized(value)) * max(bounds.width - 2 * r, 1)
    }

    private func value(atX x: CGFloat) -> Double {
        let r = thumbRadius
        let t = Double(min(max((x - r) / max(bounds.width - 2 * r, 1), 0), 1))
        return range.lowerBound + t * span
    }

    private func format(_ value: Double, using formatter: ((Double) -> String)?) -> String {
        if let formatter { return formatter(value) }
        return String(format: span >= 10 ? "%.0f" : "%.2f", value)
    }

    // MARK: Interaction

    private func pressBegan(atX x: CGFloat) {
        guard isEnabled else { return }
        isTracking = true
        pressedTarget = 1
        onEditingChanged?(true)

        let lx = thumbX(lowerValue)
        let ux = thumbX(upperValue)
        let reach = max(thumbRadius * 1.6, 22)
        let toLower = abs(x - lx)
        let toUpper = abs(x - ux)

        if min(toLower, toUpper) <= reach {
            if abs(lx - ux) < 1 {
                drag = .undecided(startX: x)
            } else {
                drag = toLower <= toUpper ? .lower : .upper
            }
        } else if x > lx && x < ux {
            drag = .range(startLower: lowerValue, startUpper: upperValue, startX: x)
        } else {
            drag = x < lx ? .lower : .upper
            pressMoved(toX: x)
        }
        setNeedsRender()
    }

    private func pressMoved(toX x: CGFloat) {
        guard let current = drag else { return }
        switch current {
        case .undecided(let startX):
            guard abs(x - startX) > 2 else { return }
            drag = x > startX ? .upper : .lower
            pressMoved(toX: x)
        case .lower:
            setValuesFromUser(lower: min(value(atX: x), upperValue), upper: upperValue, moving: .lower)
        case .upper:
            setValuesFromUser(lower: lowerValue, upper: max(value(atX: x), lowerValue), moving: .upper)
        case .range(let startLower, let startUpper, let startX):
            let width = startUpper - startLower
            let travel = Double(max(bounds.width - 2 * thumbRadius, 1))
            var newLower = startLower + Double(x - startX) / travel * span
            newLower = min(max(newLower, range.lowerBound), range.upperBound - width)
            newLower = quantize(newLower)
            setValuesFromUser(lower: newLower, upper: newLower + width, moving: nil)
        }
        setNeedsRender()
    }

    private func pressEnded() {
        guard isTracking else { return }
        isTracking = false
        drag = nil
        pressedTarget = 0
        onEditingChanged?(false)
        setNeedsRender()
    }

    private func resetToDefault() {
        guard isEnabled else { return }
        setValuesFromUser(lower: defaultLower ?? lowerValue, upper: defaultUpper ?? upperValue, moving: nil)
    }

    private func step(_ thumb: Thumb, _ direction: Double) {
        switch thumb {
        case .lower:
            setValuesFromUser(lower: min(lowerValue + direction * stepSize, upperValue), upper: upperValue, moving: .lower)
        case .upper:
            setValuesFromUser(lower: lowerValue, upper: max(upperValue + direction * stepSize, lowerValue), moving: .upper)
        }
    }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time

        var lowerTarget = 0.0
        var upperTarget = 0.0
        var rangeTarget = 0.0
        switch drag {
        case .lower: lowerTarget = 1
        case .upper: upperTarget = 1
        case .range: rangeTarget = 1
        case .undecided: lowerTarget = 1; upperTarget = 1
        case nil: break
        }

        let k = reduceMotion ? 1 : 1 - exp(-dt * 18)
        lowerPressed += (lowerTarget - lowerPressed) * k
        upperPressed += (upperTarget - upperPressed) * k
        rangePressed += (rangeTarget - rangePressed) * k

        let moving = abs(lowerTarget - lowerPressed) + abs(upperTarget - upperPressed)
            + abs(rangeTarget - rangePressed) > 0.003
        if !moving {
            lowerPressed = lowerTarget
            upperPressed = upperTarget
            rangePressed = rangeTarget
            lastTime = 0
        }
        return base || moving
    }

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)

        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        let width = bounds.width
        let height = bounds.height
        let trackY = -height * 0.5 + trackAreaHeight * 0.5

        var splitX: CGFloat = 0
        if showsValueLabels {
            let texts = [format(lowerValue, using: valueFormatter), format(upperValue, using: valueFormatter)]
            let widths = texts.map { CGFloat($0.count) * fontSize * 0.62 + 6 }
            var lx = thumbX(lowerValue)
            var ux = thumbX(upperValue)

            // Keep the two labels apart, and inside the view
            let needed = (widths[0] + widths[1]) * 0.5 + 4
            if ux - lx < needed {
                let mid = (lx + ux) * 0.5
                lx = mid - needed * 0.5
                ux = mid + needed * 0.5
            }
            let shiftLeft = max(0, ux + widths[1] * 0.5 - width)
            let shiftRight = max(0, widths[0] * 0.5 - lx)
            lx += shiftRight - shiftLeft
            ux += shiftRight - shiftLeft

            let labelY = trackAreaHeight + labelHeight * 0.45
            textMask.update(texts: texts,
                            centers: [CGPoint(x: lx, y: labelY), CGPoint(x: ux, y: labelY)],
                            canvasSize: bounds.size, fontSize: fontSize, scale: scale)
            splitX = (lx + ux) * 0.5 - width * 0.5
        }

        let hasText = showsValueLabels && textMask.texture != nil
        var info = LURangeSliderInfo(
            textRect: textMask.centeredRect,
            lower: Float(normalized(lowerValue)),
            upper: Float(normalized(upperValue)),
            trackY: Float(trackY),
            thumbRadius: Float(thumbRadius),
            lowerPressed: Float(lowerPressed),
            upperPressed: Float(upperPressed),
            rangePressed: Float(rangePressed),
            hasText: hasText ? 1 : 0,
            labelSplitX: Float(splitX),
            padding: (0, 0, 0)
        )
        encoder.setFragmentBytes(&info, length: MemoryLayout<LURangeSliderInfo>.stride, index: 1)
        encoder.setFragmentTexture(hasText ? textMask.texture : LumenTextMask.empty, index: 0)
    }

    /// Thumb rect in view coordinates (y down on iOS, y up on macOS).
    private func thumbRect(_ thumb: Thumb, yDown: Bool) -> CGRect {
        let x = thumbX(thumb == .lower ? lowerValue : upperValue)
        let r = max(thumbRadius, 22)
        let centerYUp = trackAreaHeight * 0.5
        let y = yDown ? bounds.height - centerYUp : centerYUp
        return CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)
    }

    // MARK: - UIKit

    #if canImport(UIKit)
    private final class ThumbElement: UIAccessibilityElement {
        var onIncrement: () -> Void = {}
        var onDecrement: () -> Void = {}
        override func accessibilityIncrement() { onIncrement() }
        override func accessibilityDecrement() { onDecrement() }
    }

    private lazy var thumbElements: [ThumbElement] = [Thumb.lower, .upper].map { thumb in
        let element = ThumbElement(accessibilityContainer: self)
        element.accessibilityTraits = .adjustable
        element.onIncrement = { [weak self] in self?.step(thumb, 1) }
        element.onDecrement = { [weak self] in self?.step(thumb, -1) }
        return element
    }

    private func setupInteraction() {
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:))))
        isMultipleTouchEnabled = false
        isAccessibilityElement = false
        updateAccessibilityElements()
    }

    private func updateAccessibilityElements() {
        let names = ["Minimum", "Maximum"]
        let values = [lowerValue, upperValue]
        for (index, element) in thumbElements.enumerated() {
            element.accessibilityLabel = "\(label), \(names[index])"
            element.accessibilityValue = format(values[index], using: valueFormatter)
            element.accessibilityFrameInContainerSpace = thumbRect(index == 0 ? .lower : .upper, yDown: true)
        }
    }

    public override var accessibilityElements: [Any]? {
        get {
            updateAccessibilityElements()
            return thumbElements
        }
        set { super.accessibilityElements = newValue }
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
        pressBegan(atX: touch.location(in: self).x)
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        guard let touch = touches.first else { return }
        pressMoved(toX: touch.location(in: self).x)
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        pressEnded()
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        pressEnded()
    }

    // MARK: - AppKit

    #else
    private final class ThumbElement: NSAccessibilityElement {
        var onIncrement: () -> Void = {}
        var onDecrement: () -> Void = {}

        override func accessibilityPerformIncrement() -> Bool {
            onIncrement()
            return true
        }

        override func accessibilityPerformDecrement() -> Bool {
            onDecrement()
            return true
        }
    }

    private lazy var thumbElements: [ThumbElement] = [Thumb.lower, .upper].map { thumb in
        let element = ThumbElement()
        element.setAccessibilityRole(.slider)
        element.setAccessibilityParent(self)
        element.onIncrement = { [weak self] in self?.step(thumb, 1) }
        element.onDecrement = { [weak self] in self?.step(thumb, -1) }
        return element
    }

    private var hoverArea: NSTrackingArea?

    private func setupInteraction() {
        updateAccessibilityElements()
    }

    private func updateAccessibilityElements() {
        let names = ["Minimum", "Maximum"]
        let values = [lowerValue, upperValue]
        for (index, element) in thumbElements.enumerated() {
            element.setAccessibilityLabel("\(label), \(names[index])")
            element.setAccessibilityValue(NSNumber(value: values[index]))
            element.setAccessibilityValueDescription(format(values[index], using: valueFormatter))
            element.setAccessibilityFrameInParentSpace(thumbRect(index == 0 ? .lower : .upper, yDown: isFlipped))
        }
    }

    public override func isAccessibilityElement() -> Bool { true }
    public override func accessibilityRole() -> NSAccessibility.Role? { .group }
    public override func accessibilityLabel() -> String? { label }

    public override func accessibilityChildren() -> [Any]? {
        updateAccessibilityElements()
        return thumbElements
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            resetToDefault()
            return
        }
        pressBegan(atX: convert(event.locationInWindow, from: nil).x)
    }

    public override func mouseDragged(with event: NSEvent) {
        pressMoved(toX: convert(event.locationInWindow, from: nil).x)
    }

    public override func mouseUp(with event: NSEvent) {
        pressEnded()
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
    #endif
}
